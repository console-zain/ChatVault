import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'message_bubble.dart';
import '../archive/archive_models.dart';

const _locked = MethodChannel('chat_vault/locked');

// Only shown when an older Android archive still contains encrypted chats.
class LockedChatsPage extends StatefulWidget {
  const LockedChatsPage({super.key});

  @override
  State<LockedChatsPage> createState() => _LockedChatsPageState();
}

class _LockedChatsPageState extends State<LockedChatsPage> {
  final password = TextEditingController();
  late final AppLifecycleListener lifecycle;
  List<Map<String, String>>? chats;
  PreviewChat? opened;
  String? error;
  int epoch = 0;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onStateChange: (state) {
      if (state == AppLifecycleState.resumed) {
        unawaited(perform((_) => _locked.invokeMethod<void>('enter')));
      } else {
        relock();
      }
    });
    unawaited(perform((_) => _locked.invokeMethod<void>('enter')));
  }

  @override
  void dispose() {
    lifecycle.dispose();
    password.dispose();
    unawaited(_locked.invokeMethod<void>('exit').catchError((Object _) {}));
    super.dispose();
  }

  void relock() {
    epoch++;
    password.clear();
    setState(() {
      chats = null;
      opened = null;
      error = null;
      busy = false;
    });
    unawaited(_locked.invokeMethod<void>('relock').catchError((Object _) {}));
  }

  Future<void> perform(Future<void> Function(int) action) async {
    if (busy) return;
    final ticket = epoch;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action(ticket);
    } on PlatformException catch (failure) {
      if (!mounted || ticket != epoch) return;
      setState(() => error = switch (failure.code) {
        'wrong_password' => 'The previous vault password is incorrect.',
        'retry_later' => 'Too many attempts. Try again in a moment.',
        _ => 'Could not open the previous vault. Try again.',
      });
    } finally {
      if (mounted && ticket == epoch) setState(() => busy = false);
    }
  }

  Future<void> authenticate() async {
    if (password.text.isEmpty || busy) return;
    final bytes = Uint8List.fromList(utf8.encode(password.text));
    password.clear();
    try {
      await perform((ticket) async {
        await _locked.invokeMethod<void>('enter');
        await _locked.invokeMethod<void>('authenticate', bytes);
        if (!mounted || ticket != epoch) return;
        final entries = await _locked.invokeListMethod<Map<Object?, Object?>>('list');
        if (!mounted || ticket != epoch) return;
        setState(() => chats = entries!.map((entry) => entry.cast<String, String>()).toList());
      });
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Future<void> openChat(String id) => perform((ticket) async {
    final json = await _locked.invokeMethod<String>('open', id);
    if (!mounted || ticket != epoch) return;
    setState(() => opened = PreviewChat.fromArchive(jsonDecode(json!) as Map<String, dynamic>));
  });

  @override
  Widget build(BuildContext context) {
    final chat = opened;
    final entries = chats;
    return PopScope(
      canPop: chat == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => opened = null);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(chat?.name ?? 'Previous vault')),
        body: SafeArea(
          child: Column(
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error case final message?) Semantics(liveRegion: true, child: Text(message)),
              Expanded(
                child: chat != null
                    ? ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: chat.events.length,
                        itemBuilder: (context, index) => MessageBubble(
                          event: chat.events[index], showSender: true, highlighted: false, interactive: false,
                        ),
                      )
                    : entries != null
                    ? ListView(
                        children: [
                          for (final entry in entries)
                            ListTile(
                              leading: const Icon(Icons.lock_outline),
                              title: Text(entry['name']!.isEmpty ? 'Chat unavailable' : entry['name']!),
                              onTap: busy || entry['name']!.isEmpty ? null : () => openChat(entry['id']!),
                            ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          const Text('Enter the password used by the previous vault.'),
                          TextField(
                            controller: password,
                            obscureText: true,
                            enabled: !busy,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: const InputDecoration(labelText: 'Password'),
                            onSubmitted: (_) => authenticate(),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(onPressed: busy ? null : authenticate, child: const Text('Open vault')),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
