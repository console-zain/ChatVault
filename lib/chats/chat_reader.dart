import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport, RenderSliverList;

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import '../import/whatsapp_import_page.dart';
import '../theme/vault_style.dart';
import 'archive_attachment_viewer.dart';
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
  final beforeEntries = GlobalKey();
  final afterEntries = GlobalKey();
  late int anchorIndex = widget.initialEventIndex ?? 0;
  late final firstVisible = ValueNotifier(anchorIndex);
  bool dateUpdateQueued = false;
  bool jumpAtTop = false;
  bool searching = false;
  bool updatingStar = false;
  late int? highlighted = widget.initialEventIndex;

  @override
  void initState() {
    super.initState();
    scroll.addListener(scheduleVisibleDate);
  }

  @override
  void dispose() {
    firstVisible.dispose();
    query.dispose();
    searchFocus.dispose();
    scroll.dispose();
    super.dispose();
  }

  void openSearch() {
    setState(() {
      searching = true;
      highlighted = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && searching) searchFocus.requestFocus();
    });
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
                      archiveEntryDisplayTitle(event),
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

  void scheduleVisibleDate() {
    if (dateUpdateQueued) return;
    dateUpdateQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      dateUpdateQueued = false;
      if (!mounted || !scroll.hasClients || !scroll.position.hasViewportDimension) return;

      var top = scroll.position.viewportDimension;
      int? index;
      for (final (key, backwards) in [(beforeEntries, true), (afterEntries, false)]) {
        final sliver = key.currentContext?.findRenderObject();
        if (sliver is! RenderSliverList) continue;
        final viewport = RenderAbstractViewport.of(sliver);
        for (var child = sliver.firstChild; child != null; child = sliver.childAfter(child)) {
          if (!child.hasSize) continue;
          final y = child.localToGlobal(Offset.zero, ancestor: viewport).dy;
          if (y >= top || y + child.size.height <= 0) continue;
          top = y;
          final childIndex = sliver.indexOf(child);
          index = backwards ? anchorIndex - childIndex - 1 : anchorIndex + childIndex;
        }
      }
      if (index != null) firstVisible.value = index;
    });
  }

  Future<void> jumpToDate() async {
    final starts = chat.dateStarts;
    final dates = starts.keys.toList()..sort();
    if (dates.isEmpty) return;
    final entry = chat.events.elementAtOrNull(firstVisible.value);
    final current = entry?.date ?? entry?.sourceDate;
    final initial = current != null && starts.containsKey(current) ? current : dates.first;
    String dateKey(DateTime date) => date.toIso8601String().split('T').first;

    searchFocus.unfocus();
    final picked = await showDatePicker(
      context: context,
      helpText: 'Jump to date',
      confirmText: 'Jump',
      firstDate: DateTime.parse(dates.first),
      lastDate: DateTime.parse(dates.last),
      initialDate: DateTime.parse(initial),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      selectableDayPredicate: (date) => starts.containsKey(dateKey(date)),
    );
    if (!mounted || picked == null) return;
    final index = chat.dateStarts[dateKey(picked)];
    if (index != null) jumpToEntry(index, atTop: true);
  }

  void jumpToEntry(int index, {bool atTop = false}) {
    if (index < 0 || index >= chat.events.length) return;
    firstVisible.value = index;
    setState(() {
      anchorIndex = index;
      jumpAtTop = atTop;
      highlighted = atTop ? null : index;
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
    scheduleVisibleDate();
    Widget buildEntry(int index) {
      final event = events[index];
      final bubble = MessageBubble(
        event: event,
        showSender: index == 0 || events[index - 1].sender != event.sender,
        highlighted: index == highlighted,
      );
      if (event.date != null) {
        return ValueListenableBuilder(
          key: ValueKey((event.id, index)),
          valueListenable: firstVisible,
          child: bubble,
          builder: (_, visible, child) => Opacity(
            opacity: visible == index ? 0 : 1,
            child: child,
          ),
        );
      }
      return GestureDetector(
        key: ValueKey((event.id, index)),
        onLongPress: hasPrivateArchive && event.id != null ? () => toggleStar(event) : null,
        child: bubble,
      );
    }

    final body = Column(
      children: [
        Expanded(
          child: ColoredBox(
            color: scheme.surface.withValues(alpha: .64),
            child: Stack(
              children: [
                NotificationListener<ScrollMetricsNotification>(
                  onNotification: (_) {
                    scheduleVisibleDate();
                    return false;
                  },
                  child: CustomScrollView(
                    key: PageStorageKey((chat.id, widget.initialEventIndex)),
                    controller: scroll,
                    center: forward,
                    anchor: anchorIndex == 0 || jumpAtTop ? 0 : .4,
                    semanticChildCount: events.length,
                    slivers: [
                      if (anchorIndex > 0)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          sliver: SliverList(
                            key: beforeEntries,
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
                          key: afterEntries,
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
                Positioned(
                  top: 8,
                  left: 16,
                  right: 16,
                  child: IgnorePointer(
                    child: ValueListenableBuilder(
                      valueListenable: firstVisible,
                      builder: (context, index, _) {
                        final event = events.elementAtOrNull(index);
                        final date = event?.date ?? event?.sourceDate;
                        final label = date != null
                            ? formatArchiveDate(date)
                            : event?.dateUncertain == true ? 'Date uncertain' : null;
                        if (label == null) return const SizedBox.shrink();
                        return Center(
                          child: Semantics(
                            container: true,
                            excludeSemantics: true,
                            label: 'Visible date: $label',
                            child: DecoratedBox(
                              decoration: ShapeDecoration(
                                color: scheme.surface,
                                shape: const StadiumBorder(),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                child: Text(label, style: Theme.of(context).textTheme.labelSmall),
                              ),
                            ),
                          ),
                        );
                      },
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
                      child: TextField(
                        controller: query,
                        focusNode: searchFocus,
                        autofillHints: null,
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
                  Row(
                    children: [
                      const Icon(Icons.lock_outline, size: 16),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Read-only archive')),
                      IconButton(
                        tooltip: 'Jump to date',
                        onPressed: chat.dateStarts.isEmpty ? null : jumpToDate,
                        icon: const Icon(Icons.calendar_today_outlined),
                      ),
                      IconButton(
                        tooltip: searching
                            ? 'Close chat search'
                            : 'Search messages',
                        icon: Icon(searching ? Icons.close : Icons.search),
                        onPressed: searching
                            ? () => setState(() {
                                searching = false;
                                highlighted = null;
                                query.clear();
                              })
                            : openSearch,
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
        title: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            minimumSize: const Size(0, 48),
            shape: const RoundedRectangleBorder(),
          ),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ChatDetails(
              chat,
              onArchiveChanged: updateArchive,
              onJump: jumpToEntry,
              onOpenGroup: openGroup,
              onSearch: openSearch,
            ),
          )),
          child: Semantics(
            label: 'Chat details for ${chat.name}',
            excludeSemantics: true,
            child: Row(
              children: [
                ChatAvatar(chat, radius: 16),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    chat.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).appBarTheme.titleTextStyle ??
                        Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (canManageArchive)
            IconButton(
              tooltip: 'Add import',
              icon: const Icon(Icons.add),
              onPressed: addImport,
            ),
        ],
      ),
      body: body,
    );
  }
}
