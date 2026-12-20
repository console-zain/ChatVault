import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import '../archive/browser_archive.dart' show FolderImportResult;
import '../theme/vault_style.dart';
import 'whatsapp_folder_sources.dart';

class WhatsAppFolderReview extends StatefulWidget {
  const WhatsAppFolderReview(this.folder, {super.key, this.target});

  final WhatsAppFolder folder;
  final PreviewChat? target;

  @override
  State<WhatsAppFolderReview> createState() => _WhatsAppFolderReviewState();
}

class _WhatsAppFolderReviewState extends State<WhatsAppFolderReview> {
  late final groups = groupWhatsAppFolderSources(widget.folder.sources);
  late final sourceSenders = {
    for (final source in widget.folder.sources)
      source.digest: source.events.map((event) => event.sender).nonNulls.toSet(),
  };
  late final sourcePreviews = {
    for (final source in widget.folder.sources) source.digest: _sourcePreview(source),
  };
  final excluded = <String>{};
  final conversationScroll = ScrollController();
  late final destinations = widget.target == null
      ? loadPrivateArchive().then((archive) => archive.chats.where((chat) => !chat.locked).toList())
      : Future.value(<PreviewChat>[]);
  late final name = TextEditingController(
    text: widget.folder.sources.first.name.split('/').last.replaceFirst(RegExp(r'\.[^.]+$'), '').characters.take(120).toString(),
  );
  late PreviewChat? target = widget.target;
  bool? same;
  int? group;
  var step = 0;
  var busy = false;
  var merge = true;
  var privateConfirmed = false;
  String? error;
  String? kind;
  String? existingOwner;
  final self = <String>{};
  final assignments = <String, String>{};
  final nicknames = <String, String>{};
  WhatsAppFolderDraft? draft;
  FolderImportResult? result;
  List<String> unavailable = const [];
  var matchedMedia = 0;
  List<String> ignoredMedia = const [];

  List<WhatsAppFolderSource> get selected {
    final eligible = groups.length == 1 || same == true ? widget.folder.sources
        : group == null ? const <WhatsAppFolderSource>[] : groups[group!];
    return eligible.where((source) => !excluded.contains(source.digest)).toList();
  }

  List<String> get labels => {
    for (final source in selected) ...sourceSenders[source.digest]!,
  }.toList();

  Map<String, String> get known => target?.memberNames ?? const {};
  String? get owner => target?.ownSender ?? existingOwner;

  String? knownKey(String label) =>
      target?.sourceAliases[label] ?? (known.containsKey(label) ? label : null);

  String freshKey(String name, Set<String> taken) {
    var key = 'folder:$name';
    var number = 1;
    while (taken.contains(key)) {
      key = 'folder:$name:${++number}';
    }
    taken.add(key);
    return key;
  }

  void resetMappings() {
    existingOwner = null;
    kind = target?.kind ?? (labels.length > 2 ? 'group' : 'personal');
    self
      ..clear()
      ..addAll(labels.where((label) {
        final key = knownKey(label);
        return key != null ? key == owner : label.toLowerCase() == 'you';
      }));
    assignments.clear();
    nicknames.clear();
    privateConfirmed = false;
  }

  Future<void> mapPeople(String id) async {
    setState(() { busy = true; error = null; });
    try {
      final destination = widget.target ?? (id.isEmpty ? null : await openPrivateChat(id));
      if (!mounted) return;
      setState(() {
        if (step == 0 && (destination?.id != target?.id || kind == null)) {
          target = destination;
          resetMappings();
        }
        step = 1;
      });
    } on Exception catch (failure) {
      showError(failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void changeGrouping({bool? sameChat, int? choice}) {
    if (sameChat != null && conversationScroll.hasClients) {
      conversationScroll.jumpTo(0);
    }
    setState(() {
      if (sameChat != null) {
        same = sameChat;
        group = null;
      } else {
        group = choice;
      }
      kind = null;
      error = null;
    });
  }

  void changeOwner(String? value) {
    setState(() {
      existingOwner = value;
      self.removeWhere((label) => knownKey(label) != null);
      self.addAll(labels.where((label) => value != null && knownKey(label) == value));
      privateConfirmed = false;
    });
  }

  Future<void> assignPeople() async {
    final available = labels.where((label) => !self.contains(label) && knownKey(label) == null);
    final chosen = <String>{};
    var nickname = '';
    String? person;
    final selected = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: const Text('Assign sender names'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final label in available)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label),
                  value: chosen.contains(label),
                  onChanged: (value) => update(() {
                    if (value == true) {
                      chosen.add(label);
                    } else {
                      chosen.remove(label);
                    }
                  }),
                ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: '',
                decoration: const InputDecoration(labelText: 'Assign to'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('New nickname')),
                  for (final entry in {...known, ...nicknames}.entries)
                    if (entry.key != owner)
                      DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                ],
                onChanged: (value) => update(() => person = value == '' ? null : value),
              ),
              if (person == null)
                TextField(
                  maxLength: 120,
                  autofillHints: null,
                  decoration: const InputDecoration(labelText: 'Nickname'),
                  onChanged: (value) => update(() => nickname = value.trim()),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: chosen.isEmpty || (person == null && nickname.isEmpty)
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Assign'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || selected != true) return;
    setState(() {
      final key = person ?? freshKey(nickname, {...known.keys, ...nicknames.keys});
      if (person == null) nicknames[key] = nickname;
      for (final label in chosen) {
        assignments[label] = key;
      }
      error = null;
    });
  }

  WhatsAppFolderDraft makeDraft(List<WhatsAppFolderSource> sources) {
    final chatName = target?.name ?? name.text.trim();
    final usedKeys = {...known.keys, ...nicknames.keys};
    final ownKey = owner ?? freshKey('You', usedKeys);
    final members = <String, String>{};
    final keys = <String, String>{};
    if (!known.containsKey(ownKey)) members[ownKey] = 'You';
    if (kind == 'personal') {
      final contacts = known.keys.where((key) => key != ownKey);
      if (contacts.length > 1) {
        throw const FormatException('Choose which existing member is You before adding to this private chat.');
      }
      final otherLabels = labels.where((label) => !self.contains(label));
      if (otherLabels.isNotEmpty) {
        final contact = contacts.singleOrNull ?? freshKey(chatName, usedKeys);
        if (!known.containsKey(contact)) members[contact] = chatName;
        for (final label in otherLabels) {
          keys[label] = contact;
        }
      }
    } else {
      for (final label in labels.where((label) => !self.contains(label))) {
        final key = knownKey(label) ?? assignments[label] ?? freshKey(label, usedKeys);
        if (!known.containsKey(key)) members[key] = nicknames[key] ?? label;
        keys[label] = key;
      }
    }
    for (final label in self) {
      keys[label] = ownKey;
    }
    if (keys.entries.any((entry) => knownKey(entry.key) != null && knownKey(entry.key) != entry.value)) {
      throw const FormatException('A sender is already mapped to a different person in this chat.');
    }
    final names = {...known, ...members}.values.map((name) => name.toLowerCase()).toList();
    if (names.toSet().length != names.length) {
      throw const FormatException('Each participant needs a distinct name. Assign matching labels or choose a different nickname.');
    }
    return (
      target: target?.id,
      reviewedImports: [for (final source in target?.imports ?? []) source.id],
      name: chatName,
      initials: chatName.characters.first.toUpperCase(),
      kind: kind!,
      ownSender: ownKey,
      keys: keys,
      newMembers: members,
      sources: sources,
      merge: merge,
    );
  }

  Future<void> review() async {
    setState(() { busy = true; error = null; });
    try {
      makeDraft(selected);
      final media = await widget.folder.loadMedia(selected);
      if (!mounted) return;
      final prepared = makeDraft(media.sources);
      final preview = await reviewWhatsAppFolder(prepared);
      if (!mounted) return;
      setState(() {
        unavailable = media.unavailable;
        ignoredMedia = media.ignored;
        matchedMedia = media.sources.fold(0, (total, source) => total + source.media.length);
        draft = prepared;
        result = preview;
        step = 2;
      });
    } on Exception catch (failure) {
      showError(failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    setState(() { busy = true; error = null; });
    try {
      final saved = await reviewWhatsAppFolder(draft!, confirmed: result);
      if (mounted) Navigator.pop(context, saved.chat);
    } on Exception catch (failure) {
      showError(failure);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void showError(Exception failure) {
    if (!mounted) return;
    setState(() => error = switch (failure) {
      FormatException(:final message) => message,
      PlatformException(code: 'chat_locked') => 'Open the locked chat first, then add the folder from the reader.',
      PlatformException(:final message?) => message,
      _ => 'The folder could not be imported. Try again.',
    });
  }

  void back() {
    if (busy) return;
    if (step == 0) {
      Navigator.pop(context);
    } else {
      setState(() { step--; error = null; });
    }
  }

  @override
  void dispose() {
    name.dispose();
    conversationScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryButton = FilledButton.styleFrom(
      minimumSize: const Size(0, 48),
      visualDensity: VisualDensity.standard,
    );

    return PopScope<PreviewChat>(
      canPop: step == 0 && !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && step > 0 && !busy) back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: back),
          title: const Text('Import folder'),
        ),
        bottomNavigationBar: step == 2 && result != null
            ? SafeArea(
                top: false,
                child: Align(
                  heightFactor: 1,
                  child: SizedBox(
                    width: 560,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: VaultPressFeedback(
                            enabled: !busy,
                            child: FilledButton(
                              style: primaryButton,
                              onPressed: busy ? null : save,
                              child: const Text('Save and open chat'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : null,
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 560,
              child: step == 0 ? _conversationStep(primaryButton) : ListView(
                key: ValueKey(step),
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    step == 1 ? 'Step 3 of 4 · Map participants' : 'Step 4 of 4 · Review import',
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: busy ? null : (step + 2) / 4,
                    semanticsLabel: 'Import progress',
                  ),
                  const SizedBox(height: 20),
                  if (error case final message?) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(message, style: TextStyle(color: theme.colorScheme.error)),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (step == 1) ..._participantFields(primaryButton),
                  if (step == 2 && result != null) ..._reviewSummary(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _participantFields(ButtonStyle primaryButton) {
    final privateChat = kind == 'personal';
    final others = labels.where((label) => !self.contains(label)).toList();
    final canMap = (target != null || name.text.trim().isNotEmpty) &&
        (labels.isEmpty || self.isNotEmpty) &&
        (target == null || target!.ownSender != null || known.isEmpty || existingOwner != null) &&
        (!privateChat || others.isEmpty || privateConfirmed);

    return [
      _section(
        'Chat details',
        [
          if (target == null) ...[
            TextField(
              controller: name,
              maxLength: 120,
              autofillHints: null,
              enabled: !busy,
              decoration: const InputDecoration(labelText: 'Chat name'),
              onChanged: (_) => setState(() => error = null),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (value, label) in [('personal', 'Private'), ('group', 'Group')])
                  ChoiceChip(
                    label: Text(label),
                    selected: kind == value,
                    onSelected: busy ? null : (_) => setState(() {
                      kind = value;
                      privateConfirmed = false;
                      error = null;
                    }),
                  ),
              ],
            ),
          ] else ...[
            Text('Add to ${target!.name}'),
            if (selected.any((source) =>
                !sourceSenders[source.digest]!.any((label) =>
                  knownKey(label) != null && knownKey(label) != target!.ownSender &&
                  label.toLowerCase() != 'you')))
              const Text('Some exports use unfamiliar sender names. Check that they belong to this chat.'),
          ],
        ],
      ),
      if (labels.isNotEmpty || (target != null && target!.ownSender == null && known.isNotEmpty)) ...[
        const SizedBox(height: 20),
        _section(
          'Who is You?',
          [
            const Text('Select the names or emoji you used in these exports.'),
            if (target != null && target!.ownSender == null && known.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: existingOwner,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Your name in the existing chat'),
                items: [
                  for (final entry in known.entries)
                    DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                ],
                onChanged: busy ? null : changeOwner,
              ),
            for (final label in labels)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(label),
                value: self.contains(label),
                onChanged: busy || knownKey(label) != null ? null : (value) => setState(() {
                  if (value == true) {
                    self.add(label);
                  } else {
                    self.remove(label);
                  }
                  privateConfirmed = false;
                  error = null;
                }),
              ),
          ],
          panel: true,
        ),
      ],
      if (others.isNotEmpty) ...[
        const SizedBox(height: 20),
        if (privateChat)
          _section(
            'Private contact',
            [
              Text(others.join(', ')),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(others.length == 1
                    ? 'This is the other person in the chat'
                    : 'These names belong to one person'),
                value: privateConfirmed,
                onChanged: busy ? null : (value) => setState(() => privateConfirmed = value!),
              ),
            ],
            panel: true,
          )
        else
          _section(
            'Group members',
            [
              const Text('Assign names used by the same person to one nickname.'),
              for (final label in others)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label),
                  subtitle: switch (known[knownKey(label) ?? assignments[label]] ??
                    nicknames[assignments[label]]) {
                    final display? when display != label => Text('Displays as $display'),
                    _ => null,
                  },
                ),
              OutlinedButton(
                onPressed: busy || others.every((label) => knownKey(label) != null)
                    ? null : assignPeople,
                child: const Text('Assign names to a person'),
              ),
            ],
            panel: true,
          ),
      ],
      const SizedBox(height: 20),
      _section(
        'Message matching',
        [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Merge matching entries'),
            subtitle: Text(merge ? 'Combine confirmed overlaps' : 'Keep every entry'),
            value: merge,
            onChanged: busy ? null : (value) => setState(() => merge = value),
          ),
        ],
      ),
      const SizedBox(height: 20),
      FilledButton(
        style: primaryButton,
        onPressed: busy || !canMap ? null : review,
        child: const Text('Review import'),
      ),
    ];
  }

  List<Widget> _reviewSummary() {
    final prepared = draft!;
    final review = result!;
    final chatType = prepared.kind == 'personal' ? 'private chat' : 'group chat';

    return [
      _section(
        'Destination',
        [
          Text(prepared.name, style: Theme.of(context).textTheme.headlineSmall),
          Text(target == null ? 'New $chatType' : 'Adding to an existing $chatType'),
        ],
        panel: true,
      ),
      const SizedBox(height: 24),
      _section(
        'Exports',
        [
          _reviewCount('Exports to import', selected.length - review.copies),
          _reviewCount(
            'Exact copies skipped',
            widget.folder.copies.length + review.copies,
            widget.folder.copies,
          ),
          _reviewCount(
            'Other files skipped',
            widget.folder.skipped.length + ignoredMedia.length,
            [...widget.folder.skipped, ...ignoredMedia],
          ),
          _reviewCount('Exports left out', widget.folder.sources.length - selected.length),
        ],
      ),
      const Divider(height: 32),
      _section(
        'Messages',
        [
          _reviewCount('Matched entries', review.matches),
          _reviewCount('Possible duplicates kept', review.possible),
        ],
      ),
      const Divider(height: 32),
      _section(
        'Attachments',
        [
          _reviewCount('Matched attachments', matchedMedia),
          _reviewCount('Missing or ambiguous', unavailable.length, unavailable),
        ],
      ),

    ];
  }

  Widget _section(String title, List<Widget> children, {bool panel = false}) {
    final theme = Theme.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          child: Text(title, style: theme.textTheme.titleMedium),
        ),
        const SizedBox(height: 8),
        ...children,
      ],
    );
    if (!panel) return content;
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surface,
      child: Padding(padding: const EdgeInsets.all(16), child: content),
    );
  }

  Widget _reviewCount(String label, int count, [List<String> files = const []]) {
    final row = Row(
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 8),
        Text('$count', style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
    if (files.isEmpty) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(top: 8, bottom: 8, end: 40),
        child: Semantics(label: '$label · $count', excludeSemantics: true, child: row),
      );
    }
    return Semantics(
      container: true,
      child: ExpansionTile(
        internalAddSemanticForOnTap: true,
        title: row,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedAlignment: AlignmentDirectional.centerStart,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final file in files)
            Semantics(
              container: true,
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(file)),
            ),
        ],
      ),
    );
  }

  Widget _conversationStep(ButtonStyle primaryButton) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Step 2 of 4 · Confirm the conversation', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: busy ? null : .5,
          semanticsLabel: 'Import progress',
        ),
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            groups.length > 1 ? 'Do these exports belong to the same chat?' : 'Review the exports',
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 8),
        if (groups.length > 1) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (value, label) in [(true, 'Same chat'), (false, 'Different chats')]) ...[
                if (!value) const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    selected: same == value,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        visualDensity: VisualDensity.standard,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        backgroundColor: same == value ? colors.primaryContainer : colors.surface,
                        foregroundColor: same == value ? colors.onPrimaryContainer : colors.onSurface,
                        side: BorderSide(color: same == value ? colors.primary : colors.outline),
                      ),
                      onPressed: busy ? null : () => changeGrouping(sameChat: value),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (same == value) ...[
                            const Icon(Icons.check, size: 16),
                            const SizedBox(width: 4),
                          ],
                          Flexible(child: Text(label, textAlign: TextAlign.center)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
        ],
        Text(
          same == false
              ? 'Choose one conversation to import.'
              : same == true
              ? 'The selected exports will be reviewed together.'
              : 'Open a conversation to see its files and message previews.',
          style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
      ],
    );
    Widget sourceTile(WhatsAppFolderSource source, {required bool editable}) {
      final title = Text(source.name);
      final subtitle = Text(
        sourcePreviews[source.digest]!,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      );
      if (!editable) return ListTile(title: title, subtitle: subtitle);
      return CheckboxListTile(
        title: title,
        subtitle: subtitle,
        value: !excluded.contains(source.digest),
        onChanged: busy ? null : (included) => setState(() {
          if (included == true) {
            excluded.remove(source.digest);
          } else {
            excluded.add(source.digest);
          }
          kind = null;
          error = null;
        }),
      );
    }

    final cards = <Widget>[
      for (final (index, sources) in groups.indexed) ...[
        if (index > 0) const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              ExpansionTile(
                key: PageStorageKey((same, index)),
                tilePadding: same == false
                    ? const EdgeInsetsDirectional.only(start: 60, end: 16)
                    : null,
                title: Text(
                  'Conversation ${index + 1} · ${sources.length} ${sources.length == 1 ? 'export' : 'exports'}',
                ),
                subtitle: Text({
                  for (final source in sources) ...sourceSenders[source.digest]!,
                }.join(', '), maxLines: 2, overflow: TextOverflow.ellipsis),
                children: [
                  for (final source in sources)
                    sourceTile(
                      source,
                      editable: groups.length == 1 || same == true || group == index,
                    ),
                ],
              ),
              if (same == false)
                PositionedDirectional(
                  start: 8,
                  top: 8,
                  child: Semantics(
                    label: 'Conversation ${index + 1}, ${sources.first.name}',
                    child: Radio<int>(value: index, enabled: !busy),
                  ),
                ),
            ],
          ),
        ),
      ],
    ];
    final count = selected.length;
    final footer = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (count > 0)
          Text(
            count == 1 ? '1 export selected' : '$count exports selected',
            style: theme.textTheme.labelLarge,
          ),
        if (error case final message?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(message, style: TextStyle(color: colors.error)),
            ),
          ),
        if (widget.target != null) ...[
          const SizedBox(height: 8),
          Text('Add to ${widget.target!.name}', maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 12),
          FilledButton(
            style: primaryButton,
            onPressed: busy || count == 0 ? null : () => mapPeople(widget.target!.id),
            child: const Text('Confirm and continue'),
          ),
        ] else
          _destinationPicker(primaryButton),
      ],
    );

    Widget selectableCards(Widget child) => same == false
        ? RadioGroup<int>(
            groupValue: group,
            onChanged: (value) => changeGrouping(choice: value),
            child: child,
          )
        : child;

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
        if (constraints.maxHeight < 420 * textScale) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              header,
              const SizedBox(height: 16),
              selectableCards(Column(children: cards)),
              const SizedBox(height: 16),
              footer,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), child: header),
            Expanded(
              child: selectableCards(ListView(
                key: const PageStorageKey('folder-conversations'),
                controller: conversationScroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                children: cards,
              )),
            ),
            const Divider(height: 1),
            Padding(padding: const EdgeInsets.all(16), child: footer),
          ],
        );
      },
    );
  }



  String _destinationId = '';

  Widget _destinationPicker(ButtonStyle primaryButton) => FutureBuilder<List<PreviewChat>>(
    future: destinations,
    builder: (context, snapshot) {
      final choices = snapshot.data ?? const [];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (choices.isNotEmpty && selected.isNotEmpty) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _destinationId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Import destination'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Create new chat')),
                for (final chat in choices)
                  DropdownMenuItem(value: chat.id, child: Text('Add to ${chat.name}')),
              ],
              onChanged: busy ? null : (value) => setState(() => _destinationId = value!),
            ),
            const SizedBox(height: 8),
            Text(
              _destinationId.isEmpty
                  ? 'Saves the selected exports as a separate chat.'
                  : 'Adds the selected exports to this chat. You can review matching messages before saving.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (snapshot.hasError)
            const Text('Existing chats could not be loaded.'),
          const SizedBox(height: 16),
          FilledButton(
            style: primaryButton,
            onPressed: busy || selected.isEmpty || snapshot.connectionState != ConnectionState.done
                ? null : () => mapPeople(_destinationId),
            child: const Text('Continue to participants'),
          ),
        ],
      );
    },
  );
}

String _sourcePreview(WhatsAppFolderSource source) {
  final dates = source.events.map((event) => event.date).nonNulls.toList()..sort();
  final range = dates.isEmpty ? 'Dates unknown' : dates.first == dates.last
      ? formatArchiveDate(dates.first)
      : '${formatArchiveDate(dates.first)} – ${formatArchiveDate(dates.last)}';
  final example = source.events.where((event) => event.sender != null).firstOrNull;
  return example == null ? range : '$range\n${example.sender}: ${example.body}';
}
