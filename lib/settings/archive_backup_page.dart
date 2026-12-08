import 'package:flutter/material.dart';

import '../archive/archive_store.dart';
import '../archive/archive_models.dart';

class ArchiveBackupPage extends StatefulWidget {
  const ArchiveBackupPage.export({super.key, required this.scope, this.chat})
    : restoring = false;

  const ArchiveBackupPage.restore({super.key})
    : restoring = true, scope = '', chat = null;

  final bool restoring;
  final String scope;
  final PreviewChat? chat;

  @override
  State<ArchiveBackupPage> createState() => _ArchiveBackupPageState();
}

class _ArchiveBackupPageState extends State<ArchiveBackupPage> {
  bool busy = false;
  ArchiveBackupReview? review;
  String? error;
  String? exported;

  Future<void> export(bool media) async {
    setState(() { busy = true; error = null; });
    try {
      final file = await exportArchiveBackup(widget.chat?.id, media);
      if (mounted) setState(() => exported = file);
    } on Exception {
      if (mounted) setState(() => error = 'The backup could not be saved. Check the destination and available storage.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> pick() async {
    setState(() { busy = true; error = null; review = null; });
    try {
      await discardArchiveBackup();
      final result = await pickArchiveBackup();
      if (mounted) setState(() => review = result);
    } on Exception {
      if (mounted) setState(() => error = 'Choose an intact ChatVault backup within the 256 MiB limit.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> restore() async {
    setState(() { busy = true; error = null; });
    try {
      final count = await restoreArchiveBackup();
      if (mounted) Navigator.of(context).pop(count);
    } on Exception {
      if (mounted) {
        setState(() {
          review = null;
          error = 'The backup could not be restored. Your archive was preserved.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    if (widget.restoring) {
      discardArchiveBackup().then<void>((_) {}, onError: (Object _) {});
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inspected = review;
    final file = exported;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.restoring ? 'Restore backup' : 'Export backup'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.restoring) ...[
                const Text('Choose a ChatVault text backup or media ZIP to review before restoring.'),
                if (inspected != null) ...[
                  const SizedBox(height: 16),
                  Text('${inspected.chats} chats in the backup.'),
                  Text(inspected.media ? 'Includes attachment files.' : 'Text-only backup.'),
                  if (inspected.conflicts > 0)
                    Text('${inspected.conflicts} chats already have the same archive ID and will be skipped.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: busy || inspected.chats == inspected.conflicts ? null : restore,
                    child: Text('Restore ${inspected.chats - inspected.conflicts} new chats'),
                  ),
                ],
                OutlinedButton(
                  onPressed: busy ? null : pick,
                  child: Text(inspected == null ? 'Choose backup' : 'Choose another backup'),
                ),
              ] else ...[
                Text(widget.scope, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                const Text('Choose a format, then choose where Android saves your backup. Files can be read by anyone with access to that destination.'),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : () => export(false),
                  child: const Text('Text only'),
                ),
                OutlinedButton(
                  onPressed: busy ? null : () => export(true),
                  child: const Text('Include media in ZIP'),
                ),
                if (file != null) ...[
                  const SizedBox(height: 16),
                  Text('Saved $file'),
                ],
              ],
              if (busy) const LinearProgressIndicator(semanticsLabel: 'Working on backup'),
              if (error case final String message)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
