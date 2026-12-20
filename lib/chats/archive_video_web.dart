import 'dart:js_interop';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

Widget browserArchiveVideo(Uint8List bytes, String name, String mimeType) =>
    _ArchiveVideo(bytes: bytes, name: name, mimeType: mimeType);

class _ArchiveVideo extends StatefulWidget {
  const _ArchiveVideo({required this.bytes, required this.name, required this.mimeType});

  final Uint8List bytes;
  final String name;
  final String mimeType;

  @override
  State<_ArchiveVideo> createState() => _ArchiveVideoState();
}

class _ArchiveVideoState extends State<_ArchiveVideo> {
  late final String url;
  late final AppLifecycleListener lifecycle;
  web.HTMLVideoElement? video;
  bool failed = false;

  late final JSFunction onError = ((web.Event _) {
    if (mounted) setState(() => failed = true);
  }).toJS;

  @override
  void initState() {
    super.initState();
    final blob = web.Blob([widget.bytes.toJS].toJS, web.BlobPropertyBag(type: widget.mimeType));
    url = web.URL.createObjectURL(blob);
    lifecycle = AppLifecycleListener(onHide: () => video?.pause());
  }

  @override
  void dispose() {
    lifecycle.dispose();
    video
      ?..removeEventListener('error', onError)
      ..pause()
      ..removeAttribute('src')
      ..load();
    web.URL.revokeObjectURL(url);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 16 / 9,
    child: failed
        ? const Center(child: Text('Edge could not play this video. You can download it below.'))
        : HtmlElementView.fromTagName(
            tagName: 'video',
            onElementCreated: (element) {
              final player = element as web.HTMLVideoElement;
              video = player;
              player
                ..controls = true
                ..playsInline = true
                ..preload = 'metadata'
                ..setAttribute('aria-label', widget.name)
                ..setAttribute('disableremoteplayback', '')
                ..setAttribute('disablepictureinpicture', '')
                ..addEventListener('error', onError)
                ..src = url;
              player.style
                ..width = '100%'
                ..height = '100%'
                ..objectFit = 'contain'
                ..backgroundColor = 'black';
            },
          ),
  );
}
