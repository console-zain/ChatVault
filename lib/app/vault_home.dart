import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import '../calls/archive_calls_tab.dart';
import '../chats/archive_delete_undo.dart';
import '../chats/chat_reader.dart';
import '../chats/chat_password_dialog.dart';
import '../chats/locked_chats_page.dart';
import '../import/whatsapp_import_page.dart';
import '../settings/archive_backup_page.dart';
import '../settings/settings_tab.dart';
import '../theme/vault_style.dart';

class VaultHome extends StatefulWidget {
  final bool light;
  final int legacyLocked;
  final ValueChanged<bool> onThemeChanged;
  final List<PreviewChat> initialArchives;
  const VaultHome({
    super.key,
    required this.light,
    required this.onThemeChanged,
    required this.initialArchives,
    required this.legacyLocked,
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
  String? pendingChatDeletion;
  List<PreviewChat> get visibleArchives => pendingChatDeletion == null
      ? archives
      : archives.where((chat) => chat.id != pendingChatDeletion).toList(growable: false);
  PreviewChat? selected;
  bool opening = false;
  bool changingChat = false;
  bool protectedReader = false;
  int readerEpoch = 0;
  late final AppLifecycleListener lifecycle;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onHide: _relock);
  }

  void _relock() {
    readerEpoch++;
    releaseChatAccess();
    if (!mounted || !protectedReader) return;
    final home = ModalRoute.of(context);
    if (home != null) Navigator.of(context).popUntil((route) => route == home);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 840;
        final library = Scaffold(
          extendBody: !wide,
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
            child: Builder(builder: (context) {
              final bottomInset = wide ? 0.0 : MediaQuery.paddingOf(context).bottom;
              return switch (tab) {
                0 => ArchiveCallsTab(
                  archives: visibleArchives,
                  bottomInset: bottomInset,
                  onOpen: (chat, event, index) => openChat(
                    chat, false, eventId: event.id, eventIndex: index,
                  ),
                ),
                1 => chats(wide, bottomInset),
                _ => SettingsTab(
                  light: widget.light,
                  bottomInset: bottomInset,
                  onThemeChanged: widget.onThemeChanged,
                  archiveCount: visibleArchives.where((chat) => !chat.locked).length,
                  onRestore: restoreBackup,
                ),
              };
            }),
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
                    child: switch (selected?.id == pendingChatDeletion ? null : selected) {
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ink = scheme.onSurface;
    final light = theme.brightness == Brightness.light;
    final selectedFill = light ? scheme.primary : scheme.primaryContainer;
    final selectedInk = light ? scheme.onPrimary : scheme.onPrimaryContainer;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [
                BoxShadow(color: Colors.black38, offset: Offset(0, 4), blurRadius: 16),
              ],
            ),
            child: GlassSurface(
              radius: 999,
              tintOpacity: .66,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: tab == i,
                        button: true,
                        inMutuallyExclusiveGroup: true,
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            customBorder: const _NavigationPill(),
                            focusColor: light && tab == i
                                ? scheme.onPrimary.withValues(alpha: .16)
                                : scheme.primary.withValues(alpha: .24),
                            onTap: () {
                              FocusManager.instance.primaryFocus?.unfocus();
                              setState(() => tab = i);
                            },
                            child: Ink(
                              decoration: ShapeDecoration(
                                color: tab == i ? selectedFill : Colors.transparent,
                                shape: const _NavigationPill(),
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 48),
                                child: Center(
                                  heightFactor: 1,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                                    child: Text(
                                      labels[i],
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: tab == i ? selectedInk : ink,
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
      for (final chat in chats) {
        final entry = canManageArchive ? PreviewChat.catalog(chat) : chat;
        final index = archives.indexWhere((saved) => saved.id == chat.id);
        if (index < 0) {
          archives.insert(0, entry);
        } else {
          archives[index] = entry;
        }
      }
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


  Widget chats(bool wide, double bottomInset) {
    final term = query.text.trim().toLowerCase();
    final visible = visibleArchives;
    final matches = visible.where(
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
            padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset),
            children: [
              if (visible.isEmpty)
                ListTile(
                  title: const Text('Import a WhatsApp export'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => importChat(wide),
                )
              else if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No chat names match this search.'),
                ),
              if (widget.legacyLocked > 0)
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Open chats from the previous vault'),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const LockedChatsPage()),
                  ),
                ),
              for (final chat in filtered) ...[
                CallbackShortcuts(
                  bindings: {
                    if (canManageArchive) ...{
                      const SingleActivator(LogicalKeyboardKey.contextMenu): () => showChatActions(chat),
                      const SingleActivator(LogicalKeyboardKey.f10, shift: true): () => showChatActions(chat),
                    },
                  },
                  child: GestureDetector(
                    onSecondaryTap: canManageArchive ? () => showChatActions(chat) : null,
                    child: ListTile(
                      selected: wide && chat.id == selected?.id,
                      selectedTileColor: Theme.of(
                        context,
                      ).colorScheme.primaryContainer,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(vaultCornerRadius),
                      ),
                      onTap: () => openChat(chat, wide),
                      onLongPress: canManageArchive ? () => showChatActions(chat) : null,
                      leading: ChatAvatar(chat),
                      title: Semantics(
                        label: [
                          chat.name,
                          if (chat.locked) 'Locked',
                          if (chat.pinned) 'Pinned',
                        ].join(', '),
                        excludeSemantics: true,
                        child: Text(chat.name),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Tooltip(
                            message: 'WhatsApp export',
                            child: Icon(Icons.chat_bubble_outline, size: 18),
                          ),
                          if (chat.locked)
                            const Padding(
                              padding: EdgeInsets.only(left: 4),
                              child: Tooltip(
                                message: 'Locked',
                                excludeFromSemantics: true,
                                child: Icon(Icons.lock_outline, size: 16),
                              ),
                            ),
                          if (chat.pinned)
                            const Padding(
                              padding: EdgeInsets.only(left: 4),
                              child: Tooltip(
                                message: 'Pinned',
                                excludeFromSemantics: true,
                                child: Icon(Icons.push_pin_outlined, size: 16),
                              ),
                            ),
                        ],
                      ),
                    ),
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
    lifecycle.dispose();
    releaseChatAccess();
    query.dispose();
    super.dispose();
  }

  Future<void> openChat(
    PreviewChat chat,
    bool wide, {
    String? eventId,
    int? eventIndex,
  }) async {
    if (opening || changingChat) return;
    opening = true;
    final epoch = readerEpoch;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final locked = chat.summary && await chatNeedsPassword(chat.id);
      if (!mounted) return;
      if (locked) {
        final authenticated = await showChatPasswordDialog(
          context, chatId: chat.id, chatName: chat.name, action: ChatPasswordAction.open,
        );
        if (!authenticated) return;
      }
      if (!mounted) return;
      final opened = chat.summary ? await openPrivateChat(chat.id) : chat;
      if (!mounted || locked && epoch != readerEpoch) return;
      final index = eventId == null
          ? eventIndex
          : opened.events.indexWhere((event) => event.id == eventId);
      if (index != null && index < 0) return;
      if (wide && !locked) {
        setState(() {
          selected = opened;
          tab = 1;
        });
      } else {
        protectedReader = locked;
        final route = Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ChatReader(
            opened,
            initialEventIndex: index,
            onArchiveChanged: updateArchive,
          ),
        ));
        if (locked) await route;
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The conversation could not be opened.')),
        );
      }
    } finally {
      protectedReader = false;
      releaseChatAccess();
      opening = false;
    }
  }

  Future<void> showChatActions(PreviewChat chat) async {
    if (opening || changingChat) return;
    changingChat = true;
    try {
      final action = await showModalBottomSheet<String>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete'),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
              ListTile(
                leading: const Icon(Icons.push_pin_outlined),
                title: Text(chat.pinned ? 'Unpin' : 'Pin'),
                onTap: () => Navigator.pop(context, 'pin'),
              ),
              if (!chat.locked)
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: const Text('Lock chat'),
                  onTap: () => Navigator.pop(context, 'lock'),
                ),
            ],
          ),
        ),
      );
      if (!mounted || action == null) return;
      switch (action) {
        case 'lock':
          final locked = await showChatPasswordDialog(
            context, chatId: chat.id, chatName: chat.name, action: ChatPasswordAction.lock,
          );
          if (!locked || !mounted) return;
          if (selected?.id == chat.id) setState(() => selected = null);
        case 'pin':
          await setArchivePinned(chat.id, !chat.pinned);
        case 'delete':
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Delete chat?'),
              content: Text('Delete ${chat.name} and its imports from ChatVault? Original files outside the app stay on your device.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete chat')),
              ],
            ),
          );
          if (confirmed != true || !mounted) return;
          setState(() => pendingChatDeletion = chat.id);
          if (!await confirmDeleteAfterUndoWindow(context, 'Chat scheduled for deletion.') || !mounted) return;
          await deleteArchivedChat(chat.id);
          if (mounted) updateArchive(chat.id, null);
          return;
      }
      final library = await loadPrivateArchive();
      if (!mounted) return;
      setState(() {
        archives
          ..clear()
          ..addAll(library.chats);
      });
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The chat could not be updated.')),
        );
      }
    } finally {
      changingChat = false;
      if (mounted && pendingChatDeletion != null) {
        setState(() => pendingChatDeletion = null);
      }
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

class _NavigationPill extends StadiumBorder {
  const _NavigationPill();

  @override
  bool get preferPaintInterior => false;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    return super.getOuterPath(
      const EdgeInsets.symmetric(vertical: 4).deflateRect(rect),
      textDirection: textDirection,
    );
  }
}
