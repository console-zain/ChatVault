import 'package:flutter/material.dart';

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import '../calls/archive_calls_tab.dart';
import '../chats/chat_reader.dart';
import '../import/whatsapp_import_page.dart';
import '../settings/archive_backup_page.dart';
import '../settings/settings_tab.dart';
import '../theme/vault_style.dart';

class VaultHome extends StatefulWidget {
  final bool light;
  final ValueChanged<bool> onThemeChanged;
  final List<PreviewChat> initialArchives;
  const VaultHome({
    super.key,
    required this.light,
    required this.onThemeChanged,
    required this.initialArchives,
  });

  @override
  State<VaultHome> createState() => _VaultHomeState();
}

class _VaultHomeState extends State<VaultHome> {
  static const labels = ['Calls', 'Chats', 'Settings'];
  static const icons = [
    Icons.call_outlined,
    Icons.chat_bubble_outline,
    Icons.settings_outlined,
  ];

  final query = TextEditingController();
  int tab = 1;
  late final archives = [...widget.initialArchives];
  PreviewChat? selected;
  bool opening = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 840;
        final library = Scaffold(
          appBar: AppBar(
            toolbarHeight: MediaQuery.textScalerOf(context).scale(32) + 24,
            titleSpacing: 20,
            title: Semantics(
              header: true,
              child: Text(
                labels[tab],
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.8,
                ),
              ),
            ),
            actions: [
              if (tab == 1)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: IconButton(
                    tooltip: 'Import exported chat',
                    icon: const Icon(Icons.add),
                    onPressed: () => importChat(wide),
                  ),
                ),
            ],
          ),
          body: SafeArea(
            bottom: wide,
            child: switch (tab) {
              0 => ArchiveCallsTab(
                archives: archives,
                onOpen: (chat, event, index) => openChat(
                  chat, false, eventId: event.id, eventIndex: index,
                ),
              ),
              1 => chats(wide),
              _ => SettingsTab(
                light: widget.light,
                onThemeChanged: widget.onThemeChanged,
                archiveCount: archives.length,
                onRestore: restoreBackup,
              ),
            },
          ),
          bottomNavigationBar: wide ? null : mobileNavigation(context),
        );
        if (!wide) return library;
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Row(
              children: [
                NavigationRail(
                  selectedIndex: tab,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (value) => setState(() => tab = value),
                  destinations: [
                    for (var i = 0; i < labels.length; i++)
                      NavigationRailDestination(
                        icon: Icon(icons[i]),
                        label: Text(labels[i]),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                if (tab == 1) ...[
                  SizedBox(width: 320, child: library),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: switch (selected) {
                      final chat? => ChatReader(
                        chat,
                        key: ValueKey(chat.id),
                        standalone: false,
                        onArchiveChanged: updateArchive,
                      ),
                      null => const Center(child: Text('Choose an exported chat to begin.')),
                    },
                  ),
                ] else
                  Expanded(child: library),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget mobileNavigation(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final surface = dark ? scheme.surfaceContainerHigh : scheme.inverseSurface;
    final ink = dark ? scheme.onSurface : scheme.onInverseSurface;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Material(
            color: surface,
            elevation: 6,
            shadowColor: Colors.black38,
            shape: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: tab == i,
                        button: true,
                        inMutuallyExclusiveGroup: true,
                        child: Material(
                          color: tab == i ? ink : Colors.transparent,
                          shape: const StadiumBorder(),
                          child: InkWell(
                            customBorder: const StadiumBorder(),
                            focusColor: (tab == i ? surface : ink).withValues(alpha: .24),
                            onTap: () {
                              FocusManager.instance.primaryFocus?.unfocus();
                              setState(() => tab = i);
                            },
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Center(
                                heightFactor: 1,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    labels[i],
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: tab == i ? surface : ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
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

  Future<void> importChat(bool wide) async {
    final chats = await Navigator.of(context).push<List<PreviewChat>>(
      MaterialPageRoute(
        builder: (_) => WhatsAppImport(chatId: 'import-${archives.length + 1}'),
      ),
    );
    if (!mounted || chats == null || chats.isEmpty) return;
    setState(() {
      archives.insertAll(0, chats.reversed.map(
        (chat) => canManageArchive ? PreviewChat.catalog(chat) : chat,
      ));
      query.clear();
    });
    openChat(chats.last, wide);
  }

  void updateArchive(String id, PreviewChat? updated) {
    final index = archives.indexWhere((chat) => chat.id == id);
    if (index < 0) return;
    setState(() {
      if (updated == null) {
        archives.removeAt(index);
      } else {
        archives[index] = canManageArchive ? PreviewChat.catalog(updated) : updated;
      }
      if (selected?.id == id) selected = updated;
    });
  }


  Widget chats(bool wide) {
    final term = query.text.trim().toLowerCase();
    final matches = archives.where(
      (chat) => chat.name.toLowerCase().contains(term),
    );
    final filtered = [
      ...matches.where((chat) => chat.pinned),
      ...matches.where((chat) => !chat.pinned),
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Semantics(
            label: 'Search chat names',
            child: TextField(
              controller: query,
              onChanged: (_) => setState(() {}),
              decoration: vaultSearchDecoration(
                context,
                hint: 'Search chat names',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () => setState(query.clear),
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            key: const PageStorageKey('chat-library'),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              if (archives.isEmpty)
                ListTile(
                  title: const Text('Import a WhatsApp text export'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => importChat(wide),
                )
              else if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No chat names match this search.'),
                ),
              for (final chat in filtered) ...[
                ListTile(
                  selected: wide && chat.id == selected?.id,
                  selectedTileColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(vaultCornerRadius),
                  ),
                  onTap: () => openChat(chat, wide),
                  leading: ChatAvatar(chat),
                  title: Text(chat.name),
                  trailing: const Tooltip(
                    message: 'WhatsApp export',
                    child: Icon(Icons.chat_bubble_outline, size: 18),
                  ),
                ),
                const Divider(height: 1, indent: 64),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> openChat(
    PreviewChat chat,
    bool wide, {
    String? eventId,
    int? eventIndex,
  }) async {
    if (opening) return;
    opening = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final opened = chat.summary ? await openPrivateChat(chat.id) : chat;
      if (!mounted) return;
      final index = eventId == null
          ? eventIndex
          : opened.events.indexWhere((event) => event.id == eventId);
      if (index != null && index < 0) return;
      if (wide) {
        setState(() {
          selected = opened;
          tab = 1;
        });
      } else {
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ChatReader(
            opened,
            initialEventIndex: index,
            onArchiveChanged: updateArchive,
          ),
        ));
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The conversation could not be opened.')),
        );
      }
    } finally {
      opening = false;
    }
  }

  Future<void> restoreBackup() async {
    final count = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => const ArchiveBackupPage.restore()),
    );
    if (!mounted || count == null) return;
    try {
      final library = await loadPrivateArchive();
      if (!mounted) return;
      setState(() {
        archives
          ..clear()
          ..addAll(library.chats);
        tab = 1;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$count chats restored.'),
      ));
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('The backup was restored. Reopen ChatVault to refresh the library.'),
        ));
      }
    }
  }
}
