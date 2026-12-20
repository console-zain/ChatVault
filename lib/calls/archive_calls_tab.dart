import 'package:material_ui/material_ui.dart';

import '../archive/archive_models.dart';
import '../theme/vault_style.dart';

class ArchiveCallsTab extends StatefulWidget {
  const ArchiveCallsTab({
    super.key,
    required this.archives,
    required this.onOpen,
    required this.bottomInset,
  });

  final List<PreviewChat> archives;
  final double bottomInset;
  final void Function(PreviewChat chat, PreviewEvent event, int index) onOpen;

  @override
  State<ArchiveCallsTab> createState() => _ArchiveCallsTabState();
}

class _ArchiveCallsTabState extends State<ArchiveCallsTab> {
  final nameQuery = TextEditingController();
  DateTimeRange<DateTime>? dateRange;
  var sort = ArchiveCallSort.date;

  @override
  void dispose() {
    nameQuery.dispose();
    super.dispose();
  }

  String dateKey(DateTime date) => date.toIso8601String().split('T').first;

  Future<void> pickDateRange() async {
    final latest = callsInArchives(widget.archives).firstOrNull?.event.callDate;
    final anchor = DateTime.tryParse(latest ?? '') ?? DateUtils.dateOnly(DateTime.now());
    var start = dateRange?.start ?? anchor;
    var end = dateRange?.end ?? anchor;
    final picked = await showDialog<DateTimeRange<DateTime>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          Widget dateField(
            String label,
            DateTime date,
            ValueChanged<DateTime> onPicked,
          ) {
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(label),
              subtitle: Text(formatArchiveDate(dateKey(date))),
              trailing: const Icon(Icons.calendar_today_outlined),
              onTap: () async {
                final selected = await showDatePicker(
                  context: context,
                  helpText: 'Select ${label.toLowerCase()}',
                  initialDate: date,
                  firstDate: DateTime(1),
                  lastDate: DateTime(9999, 12, 31),
                  initialEntryMode: DatePickerEntryMode.calendarOnly,
                );
                if (context.mounted && selected != null) {
                  setDialogState(() => onPicked(selected));
                }
              },
            );
          }

          final invalidRange = start.isAfter(end);
          return AlertDialog(
            title: const Text('Filter by date'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                dateField('Start date', start, (date) => start = date),
                const SizedBox(height: 8),
                dateField('End date', end, (date) => end = date),
                if (invalidRange)
                  Text(
                    'End date must be on or after the start date.',
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: invalidRange
                    ? null
                    : () => Navigator.pop(
                        dialogContext,
                        DateTimeRange(start: start, end: end),
                      ),
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => dateRange = picked);
  }

  @override
  Widget build(BuildContext context) {
    final selected = dateRange;
    final dates = selected == null
        ? null
        : (
            start: dateKey(selected.start),
            end: dateKey(selected.end),
          );
    final records = callsInArchives(
      widget.archives,
      name: nameQuery.text,
      dateRange: dates,
      sort: sort,
    );
    final filtering = nameQuery.text.trim().isNotEmpty || dates != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            controller: nameQuery,
            onChanged: (_) => setState(() {}),
            decoration: vaultSearchDecoration(
              context,
              hint: 'Filter by chat name',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: nameQuery.text.isEmpty ? null : IconButton(
                tooltip: 'Clear name filter',
                onPressed: () => setState(nameQuery.clear),
                icon: const Icon(Icons.close),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton(
                onPressed: pickDateRange,
                child: const Text('Filter'),
              ),
              if (dates != null)
                TextButton(
                  onPressed: () => setState(() => dateRange = null),
                  child: const Text('Clear date range'),
                ),
              DropdownButtonHideUnderline(
                child: DropdownButton<ArchiveCallSort>(
                  value: sort,
                  items: const [
                    DropdownMenuItem(value: ArchiveCallSort.date, child: Text('Sort by date')),
                    DropdownMenuItem(value: ArchiveCallSort.name, child: Text('Sort by name')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => sort = value);
                  },
                ),
              ),
            ],
          ),
        ),
        if (dates != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              '${formatArchiveDate(dates.start)} – ${formatArchiveDate(dates.end)}',
            ),
          ),
        Expanded(
          child: records.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      filtering
                          ? 'No calls match your filters.'
                          : widget.archives.isEmpty
                              ? 'Import a WhatsApp chat to see its call records.'
                              : 'Your imported chats contain no recognized call records.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : ListView.builder(
                  key: const PageStorageKey('calls'),
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + widget.bottomInset),
                  itemCount: records.length,
                  itemBuilder: (context, index) {
                    final record = records[index];
                    final event = record.event;
                    final callDate = event.callDate;
                    final showUnknownHeader = sort == ArchiveCallSort.date && callDate == null &&
                        (index == 0 || records[index - 1].event.callDate != null);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showUnknownHeader)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text('Unknown time', style: Theme.of(context).textTheme.titleSmall),
                          ),
                        ListTile(
                          leading: ChatAvatar(record.chat),
                          title: Text(record.chat.name),
                          subtitle: Text([
                            [event.call, event.detail].nonNulls.join(' · '),
                            [
                              if (callDate != null) formatArchiveDate(callDate),
                              event.displayTime,
                              if (callDate == null && event.dateUncertain) 'Date uncertain'
                              else if (callDate == null && sort == ArchiveCallSort.name) 'Unknown date',
                            ].nonNulls.join(', '),
                          ].join('\n')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => widget.onOpen(record.chat, event, record.index),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}
