import 'package:material_ui/material_ui.dart';

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import '../platform/browser_emoji_font.dart'
    if (dart.library.js_interop) '../platform/browser_emoji_font_web.dart';
import '../theme/vault_style.dart';
import 'vault_home.dart';

final _emojiFont = loadVaultEmojiFont(vaultEmojiFamily);

class ChatVaultApp extends StatefulWidget {
  const ChatVaultApp({super.key});

  @override
  State<ChatVaultApp> createState() => _ChatVaultAppState();
}

class _ChatVaultAppState extends State<ChatVaultApp> {
  bool light = false;
  bool loading = false;
  bool loadFailed = false;
  List<PreviewChat> saved = [];
  int legacyLocked = 0;

  @override
  void initState() {
    super.initState();
    if (canManageArchive) loadArchive();
  }

  Future<void> loadArchive() async {
    setState(() {
      loading = true;
      loadFailed = false;
    });
    try {
      final emojiFont = _emojiFont;
      final archive = await loadPrivateArchive();
      await emojiFont;
      if (!mounted) return;
      setState(() {
        saved = archive.chats;
        light = archive.light;
        legacyLocked = archive.legacyLocked;
      });
    } on Exception {
      if (mounted) setState(() => loadFailed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> updateTheme(bool value, BuildContext context) async {
    if (!canManageArchive) {
      setState(() => light = value);
      return;
    }
    try {
      await saveArchiveTheme(value);
      if (mounted) setState(() => light = value);
    } on Exception {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The theme preference could not be saved.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ChatVault',
      debugShowCheckedModeBanner: false,
      theme: vaultTheme(Brightness.light),
      darkTheme: vaultTheme(Brightness.dark),
      themeMode: light ? ThemeMode.light : ThemeMode.dark,
      home: Builder(builder: (context) {
        if (loading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator(semanticsLabel: 'Opening archive')),
          );
        }
        if (loadFailed) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('The private archive could not be opened.'),
                  TextButton(onPressed: loadArchive, child: const Text('Retry')),
                ],
              ),
            ),
          );
        }
        return VaultHome(
          initialArchives: saved,
          legacyLocked: legacyLocked,
          light: light,
          onThemeChanged: (value) => updateTheme(value, context),
        );
      }),
    );
  }
}
