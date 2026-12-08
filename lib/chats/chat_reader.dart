import 'package:flutter/material.dart';

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import '../import/whatsapp_import_page.dart';
import '../theme/vault_style.dart';
import 'chat_details_page.dart';
import 'message_bubble.dart';

class ChatReader extends StatefulWidget {
  const ChatReader(
    this.chat, {
    super.key,
    this.standalone = true,
    this.initialEventIndex,
    this.onArchiveChanged,
  });

  final PreviewChat chat;
  final bool standalone;
  final int? initialEventIndex;
  final void Function(String id, PreviewChat? chat)? onArchiveChanged;

  @override
  State<ChatReader> createState() => _ChatReaderState();
}

class _ChatReaderState extends State<ChatReader> {
  final query = TextEditingController();
  final searchFocus = FocusNode();
  late PreviewChat chat = widget.chat;
  final scroll = ScrollController();
  final forward = GlobalKey();
  late int anchorIndex = widget.initialEventIndex ?? 0;
  bool searching = false;
  bool updatingStar = false;
  late int? highlighted = widget.initialEventIndex;

  @override
  void dispose() {
    query.dispose();
    searchFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> showSearchResults() async {
    final term = query.text.trim().toLowerCase();
    if (term.isEmpty) return;
    final events = chat.events;
    final hits = [
      for (var i = 0; i < events.length; i++)
        if (events[i].matches(term)) i,
    ];
    if (hits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No messages match this search.')),
      );
      return;
    }
    searchFocus.unfocus();
    final index = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          children: [
            Text(
              hits.length == 1 ? '1 match' : '${hits.length} matches',
              style: Theme.of(sheetContext).textTheme.titleMedium,
            ),
            Expanded(
              child: ListView.builder(
                itemCount: hits.length,
                itemBuilder: (context, position) {
                  final index = hits[position];
                  final event = events[index];
                  final label = [event.sender, event.displayTime,
                    if (event.dateUncertain) 'Date uncertain',
                  ].nonNulls.join(' · ');
                  return ListTile(
                    title: Text(
                      event.text ?? event.call ?? event.media ?? 'Archived entry',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: label.isEmpty ? null : Text(label),
                    onTap: () => Navigator.pop(sheetContext, index),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || index == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ChatReader(
          chat,
          initialEventIndex: index,
          onArchiveChanged: (id, updated) {
            if (id == chat.id) {
              updateArchive(updated);
            } else {
              widget.onArchiveChanged?.call(id, updated);
            }
          },
        ),
      ),
    );
  }

  void updateArchive(PreviewChat? updated) {
    if (!mounted) return;
    final id = chat.id;
    if (updated == null) {
      if (widget.standalone) Navigator.of(context).pop();
    } else {
      setState(() {
        chat = updated;
        if (anchorIndex >= chat.events.length) anchorIndex = 0;
        highlighted = null;
      });
    }
    widget.onArchiveChanged?.call(id, updated);
  }

  void jumpToEntry(int index) {
    if (index < 0 || index >= chat.events.length) return;
    setState(() {
      anchorIndex = index;
      highlighted = index;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) scroll.jumpTo(0);
    });
  }

  Future<void> openGroup(String id) async {
    try {
      final group = await openPrivateChat(id);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ChatReader(group, onArchiveChanged: widget.onArchiveChanged),
        ),
      );
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The group could not be opened.')),
      );
    }
  }

  Future<void> addImport() async {
    final updated = await Navigator.of(context).push<List<PreviewChat>>(
      MaterialPageRoute(
        builder: (_) => WhatsAppImport(chatId: chat.id, target: chat),
      ),
    );
    if (mounted && updated != null && updated.isNotEmpty) updateArchive(updated.single);
  }

  Future<void> toggleStar(PreviewEvent event) async {
    if (updatingStar || event.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(event.starred ? 'Remove star?' : 'Star this entry?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(event.starred ? 'Remove star' : 'Star'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    updatingStar = true;
    try {
      final updated = await starArchiveEvent(chat.id, event.id!, !event.starred);
      if (mounted) updateArchive(updated);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The star could not be saved.')),
        );
      }
    } finally {
      updatingStar = false;
    }
  }


  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final events = chat.events;
    Widget buildEntry(int index) {
      final event = events[index];
      return GestureDetector(
        key: ValueKey((event.id, index)),
        onLongPress: hasPrivateArchive && event.id != null ? () => toggleStar(event) : null,
        child: MessageBubble(
          event: event,
          showSender: index == 0 || events[index - 1].sender != event.sender,
          highlighted: index == highlighted,
        ),
      );
    }

    final body = Column(
      children: [
        Expanded(
          child: ColoredBox(
            color: scheme.surface.withValues(alpha: .64),
            child: CustomScrollView(
              key: PageStorageKey((chat.id, widget.initialEventIndex)),
              controller: scroll,
              center: forward,
              anchor: anchorIndex == 0 ? 0 : .4,
              semanticChildCount: events.length,
              slivers: [
                if (anchorIndex > 0)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => buildEntry(anchorIndex - index - 1),
                        childCount: anchorIndex,
                        semanticIndexCallback: (_, index) => anchorIndex - index - 1,
                      ),
                    ),
                  ),
                SliverPadding(
                  key: forward,
                  padding: EdgeInsets.fromLTRB(16, anchorIndex == 0 ? 16 : 0, 16, 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => buildEntry(anchorIndex + index),
                      childCount: events.length - anchorIndex,
                      semanticIndexOffset: anchorIndex,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: GlassSurface(
              radius: vaultCornerRadius,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  if (searching)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Semantics(
                        label: 'Find in chat',
                        child: TextField(
                          controller: query,
                          focusNode: searchFocus,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => showSearchResults(),
                          onChanged: (_) => setState(() => highlighted = null),
                          decoration: vaultSearchDecoration(
                            context,
                            hint: 'Find in chat',
                            suffixIcon: IconButton(
                              tooltip: 'Show search results',
                              onPressed: showSearchResults,
                              icon: const Icon(Icons.search),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      const Icon(Icons.lock_outline, size: 16),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Read-only archive')),
                      IconButton(
                        tooltip: searching
                            ? 'Close chat search'
                            : 'Search messages',
                        icon: Icon(searching ? Icons.close : Icons.search),
                        onPressed: () => setState(() {
                          searching = !searching;
                          highlighted = null;
                          if (!searching) query.clear();
                        }),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: widget.standalone,
        title: Row(
          children: [
            ChatAvatar(chat, radius: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                chat.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (canManageArchive)
            IconButton(
              tooltip: 'Add import',
              icon: const Icon(Icons.add),
              onPressed: addImport,
            ),
          IconButton(
            tooltip: 'Chat details',
            icon: const Icon(Icons.info_outline),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(
              builder: (_) => ChatDetails(
                chat,
                onArchiveChanged: updateArchive,
                onJump: jumpToEntry,
                onOpenGroup: openGroup,
                onSearch: () {
                  setState(() => searching = true);
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) searchFocus.requestFocus();
                  });
                },
              ),
            )),
          ),
        ],
      ),
      body: body,
    );
  }
}
