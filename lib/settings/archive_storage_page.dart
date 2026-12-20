import 'package:material_ui/material_ui.dart';

import '../archive/archive_store.dart';

class ArchiveStoragePage extends StatefulWidget {
  const ArchiveStoragePage({super.key});

  @override
  State<ArchiveStoragePage> createState() => _ArchiveStoragePageState();
}

class _ArchiveStoragePageState extends State<ArchiveStoragePage> {
  late Future<Map<String, int>> summary = loadArchiveStorage();

  String size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Local data')),
    body: SafeArea(
      child: FutureBuilder(
        future: summary,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: TextButton(
              onPressed: () => setState(() => summary = loadArchiveStorage()),
              child: const Text('Retry loading local data'),
            ));
          }
          final totals = snapshot.data;
          if (totals == null) {
            return const Center(child: CircularProgressIndicator(semanticsLabel: 'Loading local data'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ListTile(title: const Text('Saved chats'), trailing: Text('${totals['chats']}')),
              ListTile(
                title: Text('${totals['imports']} imported text files'),
                trailing: Text(size(totals['textBytes']!)),
              ),
              ListTile(
                title: Text('${totals['attachments']} saved attachments'),
                trailing: Text(size(totals['mediaBytes']!)),
              ),
              const ListTile(
                title: Text('Manage imports in Chat details'),
                subtitle: Text('Deleting an import removes its local files. You can export a backup from Settings.'),
              ),
            ],
          );
        },
      ),
    ),
  );
}
