import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../archive/archive_merge.dart';
import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import '../theme/vault_style.dart';
import 'whatsapp_archive_messages.dart';
import 'whatsapp_import_candidate.dart';
import 'whatsapp_folder_review.dart';
import 'whatsapp_import_summary.dart';
import 'whatsapp_text_parser.dart';
import '../platform/archive_file_picker.dart'
    if (dart.library.js_interop) '../platform/archive_file_picker_web.dart';

class WhatsAppImport extends StatefulWidget {
  const WhatsAppImport({super.key, required this.chatId, this.target});

  final String chatId;
  final PreviewChat? target;

  @override
  State<WhatsAppImport> createState() => _WhatsAppImportState();
}

class _WhatsAppImportState extends State<WhatsAppImport> {
  final name = TextEditingController();
  var busy = false;
  var saving = false;
  var folderMode = false;
  Uint8List? sourceBytes;
  String? error;
  String? filename;
  String? archiveNotice;
  String? ownSender;
  String? get explicitSelf => participants.contains('You') ? 'You' :
      participants.where((label) => label.toLowerCase() == 'you').singleOrNull;
  String get kind => widget.target?.kind ?? (participants.length > 2 ? 'group' : 'personal');
  List<WhatsAppEvent> events = [];
  List<String> participants = [];
  bool hasPreamble = false;
  bool sameChat = false;
  bool merge = true;
  final aliases = <String, String>{};
  List<WhatsAppImportCandidate> candidates = [];
  final opened = <PreviewChat>[];
  int candidateIndex = 0;
  String? batch;
  final zipStages = <String>{};
  bool keepUnmatched = false;
  Future<void> releaseZipStages(Set<String> stages) async {
    if (stages.isEmpty) return;
    try {
      await discardZipStages(stages);
    } on Exception {
      // Android retries cache cleanup when a new app process starts.
    }
  }

  void reviewCandidate(WhatsAppImportCandidate choice) {
    sourceBytes = choice.bytes;
    keepUnmatched = false;
    filename = choice.name;
    final basename = choice.name.split('/').last;
    name.text = basename.substring(0, basename.length - 4).characters.take(120).toString();
    events = choice.events;
    participants = events.map((event) => event.sender).nonNulls.toSet().toList();
    final target = widget.target;
    final owners = participants.where(
      (label) => target?.ownSender != null &&
          (target!.sourceAliases[label] ?? label) == target.ownSender,
    ).toList();
    ownSender = explicitSelf ?? owners.singleOrNull;
    aliases.clear();
    sameChat = false;
    merge = true;
    hasPreamble = choice.preamble.trim().isNotEmpty;
  }

  void advanceReview() {
    if (candidateIndex + 1 >= candidates.length) {
      Navigator.of(context).pop(opened);
    } else {
      setState(() {
        candidateIndex++;
        error = null;
        reviewCandidate(candidates[candidateIndex]);
      });
    }
  }

  Map<String, String> memberKeys(PreviewChat? target) => {
    for (final label in participants)
      label: label == ownSender && target?.ownSender != null
          ? target!.ownSender!
          : aliases.containsKey(label)
              ? (aliases[label]!.isEmpty ? label : aliases[label]!)
              : (target?.sourceAliases[label] ?? label),
  };

  Iterable<String> unfamiliar(PreviewChat target) => participants.where(
    (label) => label != ownSender &&
        !target.memberNames.containsKey(label) && !target.sourceAliases.containsKey(label),
  );

  Map<String, String> newMembers(
    PreviewChat? target,
    Map<String, String> keys,
  ) {
    final known = target?.memberNames ?? const <String, String>{};
    final names = known.values.map((value) => value.toLowerCase()).toSet();
    final additions = <String, String>{};
    for (final label in keys.values.toSet()) {
      if (known.containsKey(label)) continue;
      var name = label;
      for (var suffix = 2; !names.add(name.toLowerCase()); suffix++) {
        name = '$label ($suffix)';
      }
      additions[label] = name;
    }
    return additions;
  }

  Future<void> chooseFolder() async {
    setState(() { busy = true; error = null; });
    try {
      final folder = await pickWhatsAppFolder(loadImportDateOrder);
      if (!mounted || folder == null) return;
      if (folder.sources.isEmpty) {
        setState(() => error = 'This folder did not contain a supported WhatsApp export.');
        return;
      }
      final chat = await Navigator.of(context).push<PreviewChat>(
        MaterialPageRoute(builder: (_) => WhatsAppFolderReview(folder, target: widget.target)),
      );
      if (mounted && chat != null) Navigator.of(context).pop([chat]);
    } on Exception {
      if (mounted) setState(() => error = 'The selected folder could not be opened.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> chooseFile() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final file = await pickWhatsAppText(multiple: widget.target == null);
      if (file == null) return;
      final pickedStages = (file['zipStages'] as List<dynamic>? ?? []).cast<String>().toSet();
      if (!mounted) {
        unawaited(releaseZipStages(pickedStages));
        return;
      }
      if (pickedStages.isNotEmpty) zipStages.addAll(pickedStages);
      final message = switch (file['error']) {
        'unsupported' => 'Choose a supported WhatsApp export.',
        'invalid_archive' => 'This ZIP is damaged, unsupported, or exceeds the import limits.',
        'too_large' => 'Choose a text export of 2 MiB or less.',
        'too_many_files' => 'Choose up to 256 files totaling no more than 64 MiB.',
        'open_failed' => 'The selected file could not be opened.',
        'platform' => 'File import is available on Android and in the browser.',
        _ => null,
      };
      if (message != null) {
        setState(() => error = message);
        return;
      }
      var skipped = (file['failures'] as List<dynamic>?)?.length ?? 0;
      skipped += file['skipped'] as int? ?? 0;
      final entries = file['texts'] as List<dynamic>? ?? [file];
      final fallback = await loadImportDateOrder();
      final parsed = await readWhatsAppImportCandidates(entries, () => mounted, fallback);
      if (!mounted) return;
      final choices = parsed.candidates;
      skipped += parsed.unreadable;
      if (choices.isEmpty) {
        throw const FormatException('The selection did not contain a supported text export.');
      }
      if (!mounted) return;
      if (widget.target != null && choices.length > 1) {
        final selected = await showDialog<int>(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('Choose a conversation to add'),
            children: [
              for (final (index, choice) in choices.indexed)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, index),
                  child: Text(choice.name),
                ),
            ],
          ),
        );
        if (!mounted || selected == null) return;
        final chosen = choices[selected];
        choices.clear();
        choices.add(chosen);
      }
      final otherFiles = file['otherFiles'] as int? ?? 0;
      final skippedCompanions = file['skippedCompanions'] as int? ?? 0;
      final notices = [
        if (file['archiveName'] case final String archive) 'From $archive.',
        if (file['skippedNames'] case final List<String> names when names.isNotEmpty)
          'Skipped files: ${names.join(', ')}.',
        if (skipped > 0) '$skipped unreadable or oversized text files were skipped.',
        if (otherFiles > 0) '$otherFiles non-text files were found. File limits and matching apply.',
        if (skippedCompanions > 0) '$skippedCompanions incompatible, oversized, or ambiguous companion files were skipped.',
      ];
      final random = Random.secure();
      final token = List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      setState(() {
        candidates = choices;
        candidateIndex = 0;
        archiveNotice = notices.isEmpty ? null : notices.join(' ');
        batch = token;
        reviewCandidate(choices.first);
      });
    } on FormatException {
      if (mounted) {
        setState(() => error = 'Choose a supported UTF-8 WhatsApp text export.');
      }
    } on Exception {
      if (mounted) {
        setState(() => error = 'The selected file could not be opened.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> openConversation() async {
    if (busy) return;
    setState(() {
      busy = true;
      saving = true;
      error = null;
    });
    try {
      final target = widget.target;
      final keys = memberKeys(target);
      final additions = newMembers(target, keys);
      final overlap = target != null && merge
          ? compareArchiveOverlap(target.events, events, keys, sourcePairs: target.adjacentSourcePairs)
          : (matches: <int, String>{}, possible: <int>{});
      final messages = whatsappArchiveMessages(
        events, ownSender: keys[ownSender], keys: keys,
        matches: overlap.matches, possible: overlap.possible,
      );
      final chatName = target?.name ?? name.text.trim();
      final chat = await saveWhatsAppArchive({
        'id': widget.chatId,
        'target': target?.id,
        if (kIsWeb) 'reviewedImports': [for (final source in target?.imports ?? []) source.id],
        'batch': batch,
        'zipStage': candidates[candidateIndex].zipStage,
        if (kIsWeb) 'browserMedia': candidates[candidateIndex].browserMedia,
        'keepUnmatched': keepUnmatched,
        'name': chatName,
        'initials': chatName.characters.first.toUpperCase(),
        'avatar': 'archive',
        'kind': kind,
        'type': 'WhatsApp text export',
        'file': filename!,
        'members': additions.values.toList(),
        'newMembers': additions,
        'ownSender': keys[ownSender],
        'messages': messages,
      }, sourceBytes!);
      if (mounted) {
        if (chat.skippedMedia > 0) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${chat.skippedMedia} unavailable or ambiguous files were left out.'),
          ));
        }
        opened.add(chat);
        advanceReview();
      }
    } on Exception catch (failure) {
      if (mounted) {
        setState(() => error = switch (failure) {
          PlatformException(code: 'browser_archive', :final message) when message != null => message,
          _ => 'The chat could not be saved. Try again.',
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviewing = filename != null;
    final target = widget.target;
    final keys = memberKeys(target);
    final existingSender = target?.sourceAliases[ownSender] ??
        (target?.memberNames.containsKey(ownSender) == true ? ownSender : null);
    final senderAlreadyMapped = target?.ownSender != null &&
        existingSender != null && existingSender != target?.ownSender;
    final hasIdentityConflict = target != null && target.ownSender != null &&
        participants.any((label) => label != ownSender &&
            (target.sourceAliases[label] ?? label) == target.ownSender);
    final canAppend = target == null || sameChat &&
        !senderAlreadyMapped && !hasIdentityConflict && unfamiliar(target).every(aliases.containsKey);
    final canSave = !busy && (target != null || name.text.trim().isNotEmpty) && canAppend;
    final overlap = target != null && reviewing && merge && canAppend
        ? compareArchiveOverlap(target.events, events, keys, sourcePairs: target.adjacentSourcePairs)
        : null;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final text = theme.textTheme;
    final secondary = text.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
    final primaryButton = FilledButton.styleFrom(
      minimumSize: const Size(0, 48),
      visualDensity: VisualDensity.standard,
    );

    return PopScope<List<PreviewChat>>(
      canPop: !saving && opened.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving && opened.isNotEmpty) {
          Navigator.of(context).pop(opened);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(target == null ? 'Import WhatsApp export' : 'Add files to ${target.name}'),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 560,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Text(
                    reviewing ? 'Step 2 of 2 · Review'
                        : folderMode ? 'Step 1 of 4 · Select folder'
                        : 'Step 1 of 2 · Select files',
                    style: text.labelLarge?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  if (reviewing && candidates.length > 1)
                    Text(
                      'Conversation ${candidateIndex + 1} of ${candidates.length}',
                      style: secondary,
                    ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: busy ? null : (reviewing ? 1 : folderMode ? .25 : .5),
                    borderRadius: BorderRadius.circular(4),
                    semanticsLabel: 'Import progress',
                  ),
                  const SizedBox(height: 20),
                  if (error case final message?) ...[
                    Semantics(
                      liveRegion: true,
                      child: Card(
                        margin: EdgeInsets.zero,
                        color: colors.errorContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(message, style: TextStyle(color: colors.onErrorContainer)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (reviewing) ...[
                    ...whatsappImportSummary(
                      context,
                      events: events,
                      senderCount: participants.length,
                      chatType: kind == 'group' ? 'Group chat' : 'Personal chat',
                      candidate: candidates[candidateIndex],
                      archiveNotice: archiveNotice,
                      hasPreamble: hasPreamble,
                      keepUnmatched: keepUnmatched,
                      onKeepUnmatchedChanged: busy ? null : (value) => setState(() => keepUnmatched = value),
                    ),
                    const SizedBox(height: 20),
                    if (target == null)
                      TextField(
                        controller: name,
                        maxLength: 120,
                        autofillHints: null,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'Chat name'),
                      ),
                    if (explicitSelf == null && participants.isNotEmpty) ...[
                      Card(
                        margin: EdgeInsets.zero,
                        color: colors.surface,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Semantics(
                                container: true,
                                header: true,
                                child: Text('Which sender are you?', style: text.titleMedium),
                              ),
                              const SizedBox(height: 8),
                              Text('Choose your name or emoji to put your messages on the right.', style: secondary),
                              const SizedBox(height: 16),
                              DropdownButtonFormField<String>(
                                key: ObjectKey(events),
                                initialValue: ownSender ?? '',
                                decoration: const InputDecoration(
                                  labelText: 'Sender in the export',
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.all(Radius.circular(16)),
                                  ),
                                ),
                                isExpanded: true,
                                menuMaxHeight: 320,
                                items: [
                                  const DropdownMenuItem(value: '', child: Text('Keep original sender labels')),
                                  for (final label in participants)
                                    DropdownMenuItem(
                                      value: label,
                                      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                ],
                                onChanged: busy ? null : (value) => setState(() {
                                  ownSender = value == '' ? null : value;
                                  aliases.clear();
                                  sameChat = false;
                                }),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (target != null) const SizedBox(height: 16),
                    ],
                    if (target != null)
                      Card(
                        margin: EdgeInsets.zero,
                        color: colors.surface,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 8,
                            children: [
                              Semantics(container: true, header: true, child: Text('Add to existing chat', style: text.titleMedium)),
                              if (senderAlreadyMapped)
                                Text(
                                  'The selected sender already belongs to another participant in this chat.',
                                  style: TextStyle(color: colors.error),
                                )
                              else if (hasIdentityConflict)
                                Text(
                                  'This export has more than one sender label mapped to You. The chat cannot be appended.',
                                  style: TextStyle(color: colors.error),
                                )
                              else if (target.ownSender != null && ownSender != null && ownSender != target.ownSender)
                                Text('This file uses “$ownSender” for You. The existing chat uses “${target.ownSender}”.', style: secondary),
                              for (final label in unfamiliar(target))
                                InputDecorator(
                                  decoration: InputDecoration(labelText: 'Match $label'),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      isExpanded: true,
                                      value: aliases[label],
                                      hint: const Text('Choose who this is'),
                                      items: [
                                        const DropdownMenuItem(value: '', child: Text('Add a new participant')),
                                        for (final person in target.memberNames.entries)
                                          if (person.key != target.ownSender)
                                            DropdownMenuItem(value: person.key, child: Text(target.displayMemberName(person.key))),
                                      ],
                                      onChanged: busy ? null : (value) => setState(() => aliases[label] = value!),
                                    ),
                                  ),
                                ),
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('I verified this export belongs to the same WhatsApp chat'),
                                value: sameChat,
                                onChanged: busy ? null : (value) => setState(() => sameChat = value!),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Merge matching entries'),
                                subtitle: Text(merge ? 'Match evidenced overlaps' : 'Keep every entry'),
                                value: merge,
                                onChanged: busy ? null : (value) => setState(() => merge = value),
                              ),
                              if (overlap != null)
                                Text(
                                  '${overlap.matches.length} matches · ${overlap.possible.length} possible duplicates kept',
                                  style: secondary,
                                ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Icon(Icons.lock_outline, size: 16, color: colors.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            hasPrivateArchive
                                ? 'The chat and its source file will be saved privately on this device.'
                                : 'The chat and selected attachments are saved in this browser profile.',
                            style: secondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    VaultPressFeedback(
                      enabled: canSave,
                      child: FilledButton(
                        style: primaryButton,
                        onPressed: canSave ? openConversation : null,
                        child: Text(
                          saving ? 'Saving…' : canManageArchive
                              ? candidateIndex + 1 < candidates.length ? 'Save and review next' : 'Save and open chat'
                              : 'Open for this session',
                        ),
                      ),
                    ),
                    if (candidates.length > 1)
                      TextButton(onPressed: busy ? null : advanceReview, child: const Text('Skip this conversation')),
                    if (opened.isEmpty)
                      TextButton(onPressed: busy ? null : chooseFile, child: const Text('Choose different files')),
                  ] else if (kIsWeb) ...[
                    Semantics(
                      header: true,
                      child: Text('Choose a WhatsApp export', style: text.titleLarge),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      folderMode
                          ? 'Review the WhatsApp exports in a folder together.'
                          : 'Pick individual WhatsApp exports and their attachments.',
                      style: secondary,
                    ),
                    const SizedBox(height: 16),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: _importModeTile(false, 'Files', Icons.description_outlined)),
                          const SizedBox(width: 12),
                          Expanded(child: _importModeTile(true, 'Folder', Icons.folder_outlined)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    VaultPressFeedback(
                      enabled: !busy,
                      child: FilledButton(
                        style: primaryButton,
                        onPressed: busy ? null : folderMode ? chooseFolder : chooseFile,
                        child: Text(folderMode ? 'Choose folder' : 'Choose file'),
                      ),
                    ),
                  ] else
                    Card(
                      margin: EdgeInsets.zero,
                      color: colors.surface,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Icon(Icons.folder_open_outlined, size: 32, color: colors.onSurfaceVariant),
                            ),
                            const SizedBox(height: 12),
                            Semantics(
                              container: true,
                              header: true,
                              child: Text('Choose a WhatsApp export', style: text.titleLarge),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              hasPrivateArchive
                                  ? 'Choose WhatsApp text files up to 2 MiB each or ZIPs up to 32 MiB each.'
                                  : 'Select a WhatsApp text export.',
                              style: secondary,
                            ),
                            const SizedBox(height: 20),
                            VaultPressFeedback(
                              enabled: !busy,
                              child: FilledButton(
                                style: primaryButton,
                                onPressed: busy ? null : chooseFile,
                                child: const Text('Choose file'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _importModeTile(bool folder, String label, IconData icon) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = folderMode == folder;
    final radius = BorderRadius.circular(vaultCornerRadius);
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: !busy,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 140),
        curve: const Cubic(.23, 1, .32, 1),
        decoration: BoxDecoration(
          color: selected ? colors.primaryContainer : colors.surface,
          borderRadius: radius,
          border: Border.all(color: selected ? colors.primary : colors.outline),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: busy ? null : () => setState(() {
              folderMode = folder;
              error = null;
            }),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Icon(
                      selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                      size: 20,
                      color: selected ? colors.primary : colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Icon(icon, size: 48, color: selected ? colors.primary : colors.onSurface),
                  const SizedBox(height: 12),
                  Text(label, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    unawaited(releaseZipStages(zipStages.toSet()));
    name.dispose();
    super.dispose();
  }
}
