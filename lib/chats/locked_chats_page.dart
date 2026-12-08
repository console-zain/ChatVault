import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'message_bubble.dart';
import '../archive/archive_models.dart';

const _locked = MethodChannel('chat_vault/locked');

class LockedChatsPage extends StatefulWidget {
  const LockedChatsPage({super.key, this.chatToLock});

  final String? chatToLock;

  @override
  State<LockedChatsPage> createState() => _LockedChatsPageState();
}

class _LockedChatsPageState extends State<LockedChatsPage> {
  final password = TextEditingController();
  final confirmation = TextEditingController();
  late final AppLifecycleListener lifecycle;
  List<Map<String, String>>? chats;
  PreviewChat? opened;
  String? error;
  int? count;
  int epoch = 0;
  bool enrolled = false;
  bool busy = false;
  bool resetting = false;
  bool mutating = false;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onStateChange: (state) {
      if (state == AppLifecycleState.resumed) {
        if (!mutating) unawaited(refresh());
      } else {
        relock();
      }
    });
    unawaited(refresh());
  }

  @override
  void dispose() {
    lifecycle.dispose();
    password.dispose();
    confirmation.dispose();
    unawaited(_locked.invokeMethod<void>('exit').catchError((Object _) {}));
    super.dispose();
  }

  void relock() {
    epoch++;
    password.clear();
    confirmation.clear();
    setState(() {
      chats = null;
      opened = null;
      resetting = false;
      count = null;
      error = null;
      busy = mutating;
    });
    unawaited(_locked.invokeMethod<void>('relock').catchError((Object _) {}));
  }

  Future<void> perform(
    Future<void> Function(int ticket) action, {
    bool changesArchive = false,
  }) async {
    if (busy) return;
    final ticket = epoch;
    setState(() {
      busy = true;
      mutating = changesArchive;
      error = null;
    });
    try {
      await action(ticket);
    } on Exception catch (failure) {
      if (!mounted || ticket != epoch) return;
      final code = failure is PlatformException ? failure.code : null;
      setState(() => error = switch (code) {
        'wrong_password' => 'The password is incorrect.',
        'retry_later' => 'Too many attempts. Try again in a moment.',
        'relocked' => 'Locked chats closed. Try again.',
        _ => 'Could not complete this action. Try again.',
      });
    } finally {
      if (mounted && (ticket == epoch || changesArchive)) {
        setState(() {
          mutating = false;
          busy = false;
        });
        if (ticket != epoch &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          unawaited(refresh());
        }
      }
    }
  }

  Future<void> refresh() => perform((ticket) async {
    await _locked.invokeMethod<void>('enter');
    final status = await _locked.invokeMapMethod<String, Object?>('status');
    if (!mounted || ticket != epoch) return;
    setState(() {
      enrolled = status!['enrolled'] as bool;
      count = status['count'] as int;
    });
  });

  Future<void> authenticate() async {
    final secret = password.text;
    if (secret.isEmpty ||
        (!enrolled && (secret.runes.length < 8 || secret != confirmation.text))) {
      setState(() => error = enrolled
          ? 'Enter your password.'
          : 'Use at least 8 characters and enter the same password twice.');
      return;
    }
    final bytes = Uint8List.fromList(utf8.encode(secret));
    if (bytes.length > 1024) {
      bytes.fillRange(0, bytes.length, 0);
      setState(() => error = 'Use a shorter password.');
      return;
    }
    final id = widget.chatToLock;
    FocusScope.of(context).unfocus();
    password.clear();
    confirmation.clear();
    try {
      await perform((ticket) async {
        await _locked.invokeMethod<void>('authenticate', bytes);
        if (!mounted || ticket != epoch) return;
        setState(() => enrolled = true);
        if (id != null) {
          final result = await _locked.invokeMethod<String>('protect', id);
          if (mounted) Navigator.of(context).pop(result);
        } else {
          final entries = await _locked.invokeListMethod<Map<Object?, Object?>>('list');
          if (!mounted || ticket != epoch) return;
          setState(() => chats = entries!.map((entry) => entry.cast<String, String>()).toList());
        }
      }, changesArchive: id != null);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Future<void> openChat(String id) => perform((ticket) async {
    final json = await _locked.invokeMethod<String>('open', id);
    if (!mounted || ticket != epoch) return;
    setState(() => opened = PreviewChat.fromArchive(jsonDecode(json!) as Map<String, dynamic>));
  });

  Future<void> reset() async {
    final expected = count;
    if (expected == null) return;
    FocusScope.of(context).unfocus();
    await perform((ticket) async {
      await _locked.invokeMethod<void>('reset', expected);
      if (!mounted || ticket != epoch) return;
      confirmation.clear();
      setState(() {
        resetting = false;
        enrolled = false;
        count = 0;
      });
    }, changesArchive: true);
  }

  @override
  Widget build(BuildContext context) {
    final chat = opened;
    final entries = chats;
    final title = chat?.name ?? (resetting ? 'Reset Locked chats' : 'Locked chats');
    return PopScope(
      canPop: !mutating && chat == null && !resetting,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || mutating) return;
        epoch++;
        confirmation.clear();
        setState(() {
          opened = null;
          resetting = false;
          busy = false;
          error = null;
        });
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            if (entries != null)
              IconButton(
                tooltip: 'Lock now',
                icon: const Icon(Icons.lock_outline),
                onPressed: () {
                  relock();
                  unawaited(refresh());
                },
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error case final message?)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Semantics(liveRegion: true, child: Text(message)),
                ),
              Expanded(
                child: chat != null
                    ? ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: chat.events.length,
                        itemBuilder: (context, index) => MessageBubble(
                          event: chat.events[index],
                          showSender: true,
                          highlighted: false,
                          interactive: false,
                        ),
                      )
                    : entries != null
                    ? entries.isEmpty
                        ? const Center(child: Text('No locked chats yet'))
                        : ListView.builder(
                            itemCount: entries.length,
                            itemBuilder: (context, index) {
                              final entry = entries[index];
                              final name = entry['name']!;
                              return ListTile(
                                leading: const Icon(Icons.lock_outline),
                                title: Text(name.isEmpty ? 'Chat unavailable' : name),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: busy || name.isEmpty ? null : () => openChat(entry['id']!),
                              );
                            },
                          )
                    : Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              if (count == null) ...[
                                if (!busy)
                                  FilledButton(onPressed: refresh, child: const Text('Try again')),
                              ] else if (resetting) ...[
                                Text(
                                  'Locked chats to delete: ${count!}. This permanently removes them, '
                                  'their stored files, and the Locked chats password. '
                                  'Other chats and exports saved outside ChatVault stay.',
                                ),
                                const SizedBox(height: 16),
                                Semantics(
                                  label: 'Type RESET to confirm',
                                  child: TextField(
                                    controller: confirmation,
                                    enabled: !busy,
                                    decoration: const InputDecoration(labelText: 'Type RESET to confirm'),
                                    onChanged: (_) => setState(() {}),
                                    autocorrect: false,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Theme.of(context).colorScheme.error,
                                    foregroundColor: Theme.of(context).colorScheme.onError,
                                  ),
                                  onPressed: busy || confirmation.text != 'RESET' ? null : reset,
                                  child: const Text('Delete locked chats'),
                                ),
                              ] else ...[
                                Text(enrolled
                                    ? 'Enter your password to continue.'
                                    : 'Create a password with at least 8 characters. If you forget it, '
                                      'resetting Locked chats deletes the protected chats and their files.'),
                                const SizedBox(height: 16),
                                Semantics(
                                  label: 'Password',
                                  child: TextField(
                                    controller: password,
                                    enabled: !busy,
                                    obscureText: true,
                                    enableSuggestions: false,
                                    autocorrect: false,
                                    decoration: const InputDecoration(labelText: 'Password'),
                                    textInputAction: enrolled ? TextInputAction.done : TextInputAction.next,
                                    onSubmitted: enrolled ? (_) => authenticate() : null,
                                  ),
                                ),
                                if (!enrolled) ...[
                                  const SizedBox(height: 12),
                                  Semantics(
                                    label: 'Confirm password',
                                    child: TextField(
                                      controller: confirmation,
                                      enabled: !busy,
                                      obscureText: true,
                                      enableSuggestions: false,
                                      autocorrect: false,
                                      decoration: const InputDecoration(labelText: 'Confirm password'),
                                      onSubmitted: (_) => authenticate(),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: busy ? null : authenticate,
                                  child: Text(enrolled ? 'Unlock' : 'Create password'),
                                ),
                                if (enrolled)
                                  TextButton(
                                    onPressed: busy ? null : () {
                                      password.clear();
                                      confirmation.clear();
                                      setState(() {
                                        resetting = true;
                                        error = null;
                                      });
                                    },
                                    child: const Text('Forgot password?'),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
