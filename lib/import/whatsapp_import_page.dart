import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../archive/archive_merge.dart';
import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import 'whatsapp_archive_messages.dart';
import 'whatsapp_import_candidate.dart';
import 'whatsapp_import_summary.dart';
import 'whatsapp_text_parser.dart';
import '../platform/archive_file_picker.dart'
    if (dart.library.js_interop) '../platform/archive_file_picker_web.dart';

WhatsAppTranscript _parseWithDateOrder(
  (Uint8List, WhatsAppDateOrder) input,
) => parseWhatsAppText(utf8.decode(input.$1), dateOrder: input.$2);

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
  Uint8List? sourceBytes;
  String? error;
  String? filename;
  String? archiveNotice;
  String? ownSender;
  String kind = 'personal';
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
  WhatsAppDateOrder dateOrder = WhatsAppDateOrder.unknown;

  Future<void> changeDateOrder(WhatsAppDateOrder value) async {
    final original = sourceBytes;
    if (busy || original == null) return;
    setState(() => busy = true);
    try {
      final result = await compute(_parseWithDateOrder, (original, value));
      if (mounted) {
        setState(() {
          events = result.events;
          dateOrder = value;
        });
      }
    } on FormatException {
      if (mounted) setState(() => error = 'The dates could not be interpreted.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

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
    dateOrder = choice.dateOrder;
    filename = choice.name;
    final basename = choice.name.split('/').last;
    name.text = basename.substring(0, basename.length - 4).characters.take(120).toString();
    events = choice.events;
    participants = events.map((event) => event.sender).nonNulls.toSet().toList();
    final target = widget.target;
    kind = target?.kind ?? (participants.length > 2 ? 'group' : 'personal');
    final owners = participants.where(
      (label) => target?.ownSender != null &&
          (target!.sourceAliases[label] ?? label) == target.ownSender,
    ).toList();
    ownSender = owners.length == 1 ? owners.single : null;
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
      final parsed = await readWhatsAppImportCandidates(entries, () => mounted);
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
        events, ownSender: ownSender, keys: keys,
        matches: overlap.matches, possible: overlap.possible,
      );
      final chatName = target?.name ?? name.text.trim();
      final chat = await saveWhatsAppArchive({
        'id': widget.chatId,
        'target': target?.id,
        if (kIsWeb) 'reviewedImports': [for (final source in target?.imports ?? []) source.id],
        'batch': batch,
        'zipStage': candidates[candidateIndex].zipStage,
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
    final overlap = target != null && reviewing && merge && canAppend
        ? compareArchiveOverlap(target.events, events, keys, sourcePairs: target.adjacentSourcePairs)
        : null;
    return PopScope<List<PreviewChat>>(
      canPop: !saving && opened.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving && opened.isNotEmpty) {
          Navigator.of(context).pop(opened);
        }
      },
      child: Scaffold(
      appBar: AppBar(title: Text(target == null ? 'Import WhatsApp text' : 'Add files to ${target.name}')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(reviewing ? 'Step 2 of 2 · Review' : 'Step 1 of 2 · Select files'),
            if (reviewing && candidates.length > 1)
              Text('Conversation ${candidateIndex + 1} of ${candidates.length}'),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: busy ? null : (reviewing ? 1 : .5)),
            const SizedBox(height: 24),
            if (error != null)
              Semantics(liveRegion: true, child: Text(error!)),
            if (reviewing) ...[
              ...whatsappImportSummary(
                events: events,
                senderCount: participants.length,
                candidate: candidates[candidateIndex],
                archiveNotice: archiveNotice,
                dateOrder: dateOrder,
                hasPreamble: hasPreamble,
                keepUnmatched: keepUnmatched,
                onKeepUnmatchedChanged: busy ? null : (value) => setState(() => keepUnmatched = value),
                onDateOrderChanged: busy ? null : (value) {
                  if (value != null) changeDateOrder(value);
                },
              ),
              const SizedBox(height: 16),
              if (target == null) ...[
              TextField(
                controller: name,
                maxLength: 120,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Chat name'),
              ),
              const SizedBox(height: 16),
              InputDecorator(
                decoration: const InputDecoration(labelText: 'Chat type'),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: kind,
                    items: const [
                      DropdownMenuItem(value: 'personal', child: Text('Personal')),
                      DropdownMenuItem(value: 'group', child: Text('Group')),
                    ],
                    onChanged: busy ? null : (value) => setState(() => kind = value!),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ],
              if (participants.isNotEmpty)
                InputDecorator(
                  decoration: const InputDecoration(labelText: 'Who is You?'),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: ownSender,
                      hint: const Text('Choose your sender name'),
                      items: [
                        for (final sender in participants)
                          DropdownMenuItem(
                            value: sender,
                            child: Text(sender, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: busy ? null : (value) => setState(() => ownSender = value),
                    ),
                  ),
                ),
              if (target != null) ...[
                const SizedBox(height: 16),
                if (senderAlreadyMapped)
                  const Text('That sender already belongs to another participant in this chat. Choose the sender who represents you.')
                else if (hasIdentityConflict)
                  const Text('A different sender was marked You in this chat. Choose the original sender to resolve the conflict.')
                else if (target.ownSender != null && ownSender != null && ownSender != target.ownSender)
                  Text('This file uses “$ownSender” for You. The existing chat uses “${target.ownSender}”.'),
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
                              DropdownMenuItem(value: person.key, child: Text(person.value)),
                        ],
                        onChanged: busy ? null : (value) => setState(() => aliases[label] = value!),
                      ),
                    ),
                  ),
                CheckboxListTile(
                  title: const Text('I verified this export belongs to the same WhatsApp chat'),
                  value: sameChat,
                  onChanged: busy ? null : (value) => setState(() => sameChat = value!),
                ),
                SwitchListTile(
                  title: const Text('Merge matching entries'),
                  subtitle: Text(merge ? 'Match evidenced overlaps' : 'Keep every entry'),
                  value: merge,
                  onChanged: busy ? null : (value) => setState(() => merge = value),
                ),
                if (overlap != null)
                  Text('${overlap.matches.length} matches · ${overlap.possible.length} possible duplicates kept'),
              ],
              const SizedBox(height: 16),
              Text(
                hasPrivateArchive
                    ? 'The chat and its source file will be saved privately on this device.'
                    : 'The text archive is saved in this browser profile.',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: !busy &&
                        (target != null || name.text.trim().isNotEmpty) &&
                        (ownSender != null || participants.isEmpty) &&
                        canAppend
                    ? openConversation
                    : null,
                child: Text(
                  saving ? 'Saving…' : canManageArchive
                      ? candidateIndex + 1 < candidates.length ? 'Save and review next' : 'Save and open chat'
                      : 'Open for this session',
                ),
              ),
              if (candidates.length > 1)
                TextButton(onPressed: busy ? null : advanceReview, child: const Text('Skip this conversation')),
              if (opened.isEmpty)
                TextButton(onPressed: busy ? null : chooseFile, child: const Text('Choose different files')),
            ] else ...[
              Text(hasPrivateArchive
                  ? 'Choose WhatsApp text files up to 2 MiB each or ZIPs up to 32 MiB each.'
                  : 'Select one WhatsApp .txt export, up to 2 MiB per file.'),
              const SizedBox(height: 16),
              FilledButton(onPressed: busy ? null : chooseFile, child: const Text('Choose file')),
            ],
          ],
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
