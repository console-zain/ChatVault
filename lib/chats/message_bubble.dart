import 'package:flutter/material.dart';

import '../archive/archive_models.dart';
import '../theme/vault_style.dart';
import 'archive_attachment_viewer.dart';
import 'archive_links.dart';
import 'archive_link_opener.dart'
    if (dart.library.js_interop) 'archive_link_opener_web.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.event,
    required this.showSender,
    required this.highlighted,
    this.interactive = true,
  });

  final PreviewEvent event;
  final bool showSender, highlighted, interactive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final solid = MediaQuery.highContrastOf(context);
    final outgoing = event.outgoing;
    final bubble = switch ((dark, outgoing, solid)) {
      (true, true, true) => const Color(0xff204437),
      (true, false, true) => const Color(0xff3b302a),
      (false, true, true) => const Color(0xffd8eaca),
      (false, false, true) => const Color(0xffe9dfd0),
      (true, true, false) => const Color(0x802b5b44),
      (true, false, false) => const Color(0x805c4639),
      (false, true, false) => const Color(0xb5c4e0b7),
      (false, false, false) => const Color(0xb5eedec8),
    };
    final small = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    if (event.date case final date?) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: scheme.surface,
              shape: const StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(formatArchiveDate(date), style: small, textAlign: TextAlign.center),
            ),
          ),
        ),
      );
    }
    final call = event.call;
    final quote = event.quote;
    final sender = event.sender;
    final senderColor = sender == 'Dad'
        ? (dark ? const Color(0xffa9d3ff) : const Color(0xff23517c))
        : (dark ? const Color(0xffffcc9f) : const Color(0xff744323));
    return Semantics(
      container: true,
      label: call == null ? (outgoing ? 'You' : 'Received') : null,
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: outgoing ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * .84),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: bubble,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(vaultCornerRadius),
                  topRight: const Radius.circular(vaultCornerRadius),
                  bottomLeft: Radius.circular(outgoing ? vaultCornerRadius : 2),
                  bottomRight: Radius.circular(outgoing ? 2 : vaultCornerRadius),
                ),
                border: Border.all(
                  color: highlighted
                      ? scheme.primary
                      : scheme.onSurface.withValues(alpha: .14),
                  width: highlighted ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showSender && sender != null)
                    Text(
                      sender,
                      style: TextStyle(
                        color: senderColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (quote != null)
                    Container(
                      margin: const EdgeInsets.only(top: 4, bottom: 4),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: .66),
                        border: Border(
                          left: BorderSide(
                            color: quote.first == 'You'
                                ? scheme.primary
                                : senderColor,
                            width: 3,
                          ),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            quote.first,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(quote.last, style: small),
                        ],
                      ),
                    ),
                  if (event.attachments.isNotEmpty)
                    for (final attachment in event.attachments)
                      if (interactive)
                        TextButton(
                          onPressed: () => viewArchiveAttachment(context, attachment),
                          child: Text(attachment.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                        )
                      else
                        Text(attachment.name, style: small)
                  else if (event.media case final media?)
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        border: Border.all(color: scheme.outline),
                        borderRadius: BorderRadius.circular(vaultCornerRadius),
                      ),
                      child: _MessageInset(
                        icon: Icons.image_not_supported_outlined,
                        title: event.unavailableMediaTitle,
                        description: event.mediaOmittedAtSource ? null : media,
                      ),
                    ),
                  if (call != null)
                    _MessageInset(
                      icon: Icons.call_outlined,
                      title: call,
                      description: event.detail,
                    )
                  else if (event.media == null && event.text != null)
                    Text(event.text!),
                  if (interactive && event.media == null && call == null)
                    for (final link in linksInArchiveText(event.text))
                      TextButton(
                        onPressed: () async {
                          try {
                            await openArchiveLink(link);
                          } on Exception {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('The link could not be opened.')),
                              );
                            }
                          }
                        },
                        child: Text('Open ${link.host}', overflow: TextOverflow.ellipsis),
                      ),
                  if (event.possibleDuplicate) Text('Possible duplicate', style: small),
                  if (event.starred) Text('Starred', style: small),
                  if (event.dateUncertain) Text('Date uncertain', style: small),
                  if (event.displayTime case final time?)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(time, style: small),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageInset extends StatelessWidget {
  const _MessageInset({
    required this.icon,
    required this.title,
    this.description,
  });

  final IconData icon;
  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (description case final text?)
                Text(text, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
