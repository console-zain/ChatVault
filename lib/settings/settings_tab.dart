import 'package:material_ui/material_ui.dart';

import '../archive/archive_store.dart';
import '../import/whatsapp_text_parser.dart' show WhatsAppDateOrder;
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
    required this.bottomInset,
    required this.onRestore,
  });

  final bool light;
  final ValueChanged<bool> onThemeChanged;
  final int archiveCount;
  final double bottomInset;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const PageStorageKey('settings'),
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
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
              if (canManageArchive) ...[
                const _ImportDateOrderSetting(),
                const Divider(height: 1, indent: 56),
              ],
              if (hasPrivateArchive) ...[
                ListTile(
                  title: const Text('Local data'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const ArchiveStoragePage()),
                  ),
                ),
                const Divider(height: 1, indent: 56),
              ],
              if (canManageArchive) ...[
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
            ],
          ),
        ),
      ],
    );
  }
}

class _ImportDateOrderSetting extends StatefulWidget {
  const _ImportDateOrderSetting();

  @override
  State<_ImportDateOrderSetting> createState() => _ImportDateOrderSettingState();
}

class _ImportDateOrderSettingState extends State<_ImportDateOrderSetting> {
  final dayFirst = 'Day / month / year';
  final monthFirst = 'Month / day / year';
  late var order = loadImportDateOrder();

  Future<void> chooseOrder() async {
    final selected = await showDialog<WhatsAppDateOrder>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Import date order'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('Used when a new export’s dates don’t establish an order.'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, WhatsAppDateOrder.dayFirst),
            child: Text(dayFirst),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, WhatsAppDateOrder.monthFirst),
            child: Text(monthFirst),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    try {
      await saveImportDateOrder(selected);
      if (mounted) setState(() => order = Future.value(selected));
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The import date order could not be saved.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<WhatsAppDateOrder>(
    future: order,
    builder: (context, snapshot) => ListTile(
      title: const Text('Import date order'),
      subtitle: Text(snapshot.data == WhatsAppDateOrder.monthFirst ? monthFirst : dayFirst),
      trailing: const Icon(Icons.chevron_right),
      onTap: chooseOrder,
    ),
  );
}
