final _webAddress = RegExp(
  r'\bhttps?://[^\s<>"\u200e\u200f]+',
  caseSensitive: false,
);
final _trailingPunctuation = RegExp(r'[.,;:!?]+$');

List<Uri> linksInArchiveText(String? text) {
  if (text == null) return const [];
  final links = <Uri>{};
  for (final match in _webAddress.allMatches(text)) {
    var address = match[0]!.replaceFirst(_trailingPunctuation, '');
    if (!address.contains('(')) address = address.replaceFirst(RegExp(r'\)+$'), '');
    if (!address.contains('[')) address = address.replaceFirst(RegExp(r'\]+$'), '');
    final uri = Uri.tryParse(address);
    if (uri != null && uri.hasAuthority && uri.host.isNotEmpty && uri.userInfo.isEmpty) {
      links.add(uri);
    }
  }
  return links.toList(growable: false);
}
