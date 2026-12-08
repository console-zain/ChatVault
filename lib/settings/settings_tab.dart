import 'package:flutter/material.dart';

import '../archive/archive_store.dart';
import '../chats/locked_chats_page.dart';
import '../theme/vault_style.dart';
import 'archive_backup_page.dart';
import 'archive_help_page.dart';
import 'archive_storage_page.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({
    super.key,
    required this.light,
    required this.onThemeChanged,
    required this.archiveCount,
    required this.onRestore,
  });

  final bool light;
  final ValueChanged<bool> onThemeChanged;
  final int archiveCount;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const PageStorageKey('settings'),
      padding: const EdgeInsets.all(16),
      children: [
        GlassSurface(
          padding: EdgeInsets.zero,
          child: SwitchListTile(
            secondary: const Icon(Icons.light_mode_outlined),
            title: const Text('Light theme'),
            value: light,
            onChanged: onThemeChanged,
          ),
        ),
        const SizedBox(height: 12),
        GlassSurface(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              if (hasPrivateArchive) ...[
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Locked chats'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const LockedChatsPage()),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  title: const Text('Local data'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const ArchiveStoragePage()),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  title: const Text('Export all chats'),
                  subtitle: Text('$archiveCount saved chats'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: archiveCount == 0 ? null : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => ArchiveBackupPage.export(
                      scope: 'All $archiveCount saved chats',
                    )),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  title: const Text('Restore backup'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onRestore,
                ),
                const Divider(height: 1, indent: 56),
              ],
              ListTile(
                title: const Text('Help and privacy'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ArchiveHelp()),
                ),
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: const Text('AI and account'),
                subtitle: const Text('Coming in a future update'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showPreviewInfo(
                  context,
                  title: 'AI and account',
                  icon: Icons.person_outline,
                  message: 'AI questions and sign-in are still in development.',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

void _showPreviewInfo(
  BuildContext context, {
  required String title,
  required IconData icon,
  required String message,
}) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(icon),
      title: Text(title),
      content: Text(message),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}
