import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import '../settings/archive_backup_page.dart';
import '../theme/vault_style.dart';
import 'archive_delete_undo.dart';
import 'chat_detail_entries.dart';
import 'chat_password_dialog.dart';

class ChatDetails extends StatefulWidget {
  const ChatDetails(this.chat, {
    super.key,
    required this.onArchiveChanged,
    required this.onJump,
    required this.onSearch,
    required this.onOpenGroup,
  });

  final PreviewChat chat;
  final ValueChanged<PreviewChat?> onArchiveChanged;
  final ValueChanged<int> onJump;
  final VoidCallback onSearch;
  final Future<void> Function(String) onOpenGroup;

  @override
  State<ChatDetails> createState() => _ChatDetailsState();
}

class _ChatDetailsState extends State<ChatDetails> {
  late PreviewChat chat = widget.chat;
  bool busy = false;
  String? pendingImportDeletion;
  late Future<List<ArchiveGroupMember>> groupLinks = listArchiveGroupLinks(chat.id);

  Future<void> changeGroupLink(
    ArchiveGroupMember entry,
    bool confirmed,
  ) async {
    if (busy) return;
    final peer = chat.name;
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(confirmed ? 'Confirm same person?' : 'Remove group link?'),
        content: Text(confirmed
            ? 'Confirm that $peer in this chat is ${entry.memberName} in ${entry.groupName}.'
            : '${entry.groupName} will be removed from Groups in common for this contact.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmed ? 'Confirm' : 'Remove link'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    setState(() => busy = true);
    try {
      if (!confirmed &&
          (!await confirmDeleteAfterUndoWindow(context, 'Group link scheduled for removal.') || !mounted)) {
        return;
      }
      await saveArchiveGroupLink(chat.id, entry, confirmed);
      if (mounted) setState(() => groupLinks = listArchiveGroupLinks(chat.id));
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The group link could not be updated.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> chooseGroupMember(List<ArchiveGroupMember> candidates) async {
    final selected = await showModalBottomSheet<ArchiveGroupMember>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: Column(
          children: [
            Text('Choose the same person', style: Theme.of(context).textTheme.titleMedium),
            Expanded(
              child: ListView.builder(
                itemCount: candidates.length,
                itemBuilder: (context, index) {
                  final entry = candidates[index];
                  return ListTile(
                    title: Text(entry.memberName),
                    subtitle: Text(entry.groupName),
                    onTap: () => Navigator.pop(context, entry),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted && selected != null) await changeGroupLink(selected, true);
  }

  Future<void> changePicture({bool remove = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (remove &&
          (!await confirmDeleteAfterUndoWindow(context, 'Picture scheduled for removal.') || !mounted)) {
        return;
      }
      final picture = remove ? null : await chooseArchivePicture();
      if (!mounted || (!remove && picture == null)) return;
      final updated = await saveArchivePicture(chat.id, picture);
      if (!mounted) return;
      setState(() => chat = updated);
      widget.onArchiveChanged(updated);
    } on Exception catch (error) {
      if (mounted) {
        final message = switch (error) {
          FormatException(:final message) => message,
          PlatformException(code: 'browser_archive', :final message) => message ?? 'The picture could not be saved in this browser.',
          _ => 'Choose a supported image up to 8 MiB.',
        };
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editChat({String? sourceLabel}) async {
    if (busy) return;
    var name = sourceLabel == null ? chat.name : chat.memberNames[sourceLabel]!;
    var pinned = chat.pinned;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, setDialogState) {
        return AlertDialog(
          title: Text(sourceLabel == null ? 'Edit chat' : 'Edit participant name'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: name,
                autofocus: true,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Local name'),
                onChanged: (value) => setDialogState(() => name = value),
              ),
              if (sourceLabel == null)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pin chat'),
                  value: pinned,
                  onChanged: (value) => setDialogState(() => pinned = value),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: name.trim().isEmpty ? null : () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        );
      }),
    );
    if (confirmed != true || !mounted) return;
    name = name.trim();
    setState(() => busy = true);
    try {
      final updated = sourceLabel == null
          ? await editArchivedChat(chat.id, name, name.characters.first.toUpperCase(), pinned)
          : await renameArchiveMember(chat.id, sourceLabel, name);
      if (!mounted) return;
      setState(() => chat = updated);
      widget.onArchiveChanged(updated);
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          error.code == 'duplicate_member'
              ? 'A participant already uses that name in this chat.'
              : 'The changes could not be saved.',
        )));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> removeLock() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final removed = await showChatPasswordDialog(
        context,
        chatId: chat.id,
        chatName: chat.name,
        action: ChatPasswordAction.remove,
      );
      if (!mounted || !removed) return;
      final updated = await openPrivateChat(chat.id);
      if (!mounted) return;
      setState(() => chat = updated);
      widget.onArchiveChanged(updated);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The chat could not be refreshed.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> deleteImport(String id, String filename) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final impact = await previewImportDeletion(chat.id, id);
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete import?'),
          content: Text(
            '$filename\n\n'
            '${impact.unique} unique entries will be removed. '
            '${impact.retained} entries backed by other imports will stay. '
            '${impact.attachments} attachment files from this import will be removed. '
            'The original export outside ChatVault stays on your device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete import'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(() => pendingImportDeletion = id);
      if (!await confirmDeleteAfterUndoWindow(context, 'Import scheduled for deletion.') || !mounted) return;
      final updated = await deleteArchiveImport(chat.id, id, impact);
      if (!mounted) return;
      if (updated == null) {
        Navigator.of(context).pop();
      } else {
        setState(() => chat = updated);
      }
      widget.onArchiveChanged(updated);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The import could not be deleted. Review the impact again.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          pendingImportDeletion = null;
        });
      }
    }
  }

  Future<void> openRecords(Widget Function(PreviewChat) page) async {
    final index = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => page(chat)),
    );
    if (!mounted || index == null) return;
    Navigator.of(context).pop();
    widget.onJump(index);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
      appBar: AppBar(title: const Text('Chat details')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GlassSurface(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  ChatAvatar(chat, radius: 32),
                  const SizedBox(height: 12),
                  Text(
                    chat.name,
                    style: text.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  Text(chat.phone ?? chat.type, textAlign: TextAlign.center),
                  if (canManageArchive)
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: busy ? null : () => editChat(),
                          child: Text(chat.pinned ? 'Edit pinned chat' : 'Edit chat'),
                        ),
                        TextButton(
                          onPressed: busy ? null : () => changePicture(),
                          child: Text(chat.picture == null ? 'Add picture' : 'Change picture'),
                        ),
                        if (chat.picture != null)
                          TextButton(
                            onPressed: busy ? null : () => changePicture(remove: true),
                            child: const Text('Remove picture'),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const ListTile(
              leading: Icon(Icons.chat_bubble_outline),
              title: Text('WhatsApp export'),
              subtitle: Text(
                'The reader shows local names. Source names belong to the import record.',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.search),
              title: const Text('Search in chat'),
              onTap: busy ? null : () {
                Navigator.of(context).pop();
                widget.onSearch();
              },
            ),
            ListTile(
              leading: const Icon(Icons.perm_media_outlined),
              title: const Text('Media'),
              trailing: const Icon(Icons.chevron_right),
              onTap: busy ? null : () => openRecords(chatMediaPage),
            ),
            ListTile(
              leading: const Icon(Icons.call_outlined),
              title: const Text('Calls'),
              trailing: const Icon(Icons.chevron_right),
              onTap: busy ? null : () => openRecords(chatCallsPage),
            ),
            if (canManageArchive && chat.locked)
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('Remove lock'),
                onTap: busy ? null : removeLock,
              ),
            if (chat.members.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                chat.kind == 'group' ? 'Group members' : 'Participants',
                style: text.titleMedium,
              ),
              for (final entry in chat.memberNames.entries)
                ListTile(
                  title: Text(chat.displayMemberName(entry.key)),
                  subtitle: entry.key == chat.displayMemberName(entry.key) ? null : Text('Imported as ${entry.key}'),
                  onTap: busy ? null : entry.key == chat.personalContactKey
                      ? () => editChat()
                      : hasPrivateArchive ? () => editChat(sourceLabel: entry.key) : null,
                ),
            ],
            if (hasPrivateArchive &&
                chat.kind == 'personal' &&
                chat.memberNames.length == 2 &&
                chat.memberNames.containsKey(chat.ownSender)) ...[
              const SizedBox(height: 16),
              Text('Groups in common', style: text.titleMedium),
              FutureBuilder(
                future: groupLinks,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return ListTile(
                      title: const Text('Group links could not be loaded'),
                      trailing: TextButton(
                        onPressed: () => setState(() => groupLinks = listArchiveGroupLinks(chat.id)),
                        child: const Text('Retry'),
                      ),
                    );
                  }
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  final entries = snapshot.data!;
                  final candidates = entries.where((entry) => !entry.confirmed).toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!entries.any((entry) => entry.confirmed))
                        const ListTile(title: Text('No confirmed groups')),
                      for (final entry in entries.where((entry) => entry.confirmed))
                        ListTile(
                          title: Text(entry.groupName),
                          subtitle: Text(entry.memberName),
                          onTap: busy ? null : () async {
                            await widget.onOpenGroup(entry.group);
                            if (mounted) setState(() => groupLinks = listArchiveGroupLinks(chat.id));
                          },
                          trailing: TextButton(
                            onPressed: busy ? null : () => changeGroupLink(entry, false),
                            child: const Text('Remove link'),
                          ),
                        ),
                      if (candidates.isNotEmpty)
                        TextButton(
                          onPressed: busy ? null : () => chooseGroupMember(candidates),
                          child: const Text('Confirm a group member'),
                        ),
                    ],
                  );
                },
              ),
            ],
            const SizedBox(height: 16),
            ...chatDetailEntries(context, chat, widget.onJump),
            if (canManageArchive)
              ListTile(
                title: const Text('Export chat'),
                trailing: const Icon(Icons.chevron_right),
                onTap: busy ? null : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => ArchiveBackupPage.export(scope: chat.name, chat: chat)),
                ),
              ),
            Text('Imported files', style: text.titleMedium),
            if (chat.imports.isEmpty)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(chat.file),
              ),
            for (final source in chat.imports.where((source) => source.id != pendingImportDeletion))
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(source.name),
                trailing: TextButton(
                  onPressed: busy ? null : () => deleteImport(source.id, source.name),
                  child: const Text('Delete import'),
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}
