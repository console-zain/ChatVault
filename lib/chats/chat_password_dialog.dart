import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../archive/archive_store.dart';

enum ChatPasswordAction { lock, open, remove }

Future<bool> showChatPasswordDialog(
  BuildContext context, {
  required String chatId,
  required String chatName,
  required ChatPasswordAction action,
}) async => await showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _ChatPasswordDialog(chatId, chatName, action),
) ?? false;

class _ChatPasswordDialog extends StatefulWidget {
  const _ChatPasswordDialog(this.chatId, this.chatName, this.action);

  final String chatId, chatName;
  final ChatPasswordAction action;
  bool get setup => action == ChatPasswordAction.lock;

  @override
  State<_ChatPasswordDialog> createState() => _ChatPasswordDialogState();
}

class _ChatPasswordDialogState extends State<_ChatPasswordDialog> {
  final password = TextEditingController();
  final passwordFocus = FocusNode();
  final confirmation = TextEditingController();
  bool busy = false;
  bool limitReached = false;
  String? error;

  @override
  void initState() {
    super.initState();
    if (!widget.setup) loadAttempts();
  }

  Future<void> loadAttempts() async {
    try {
      if (await availableChatAttempts(widget.chatId) == 0 && mounted) {
        setState(() {
          limitReached = true;
          error = 'No attempts left today. Try again tomorrow.';
        });
      }
    } on Exception {
      if (mounted && !busy) {
        setState(() => error = 'The remaining attempts could not be checked.');
      }
    }
  }

  Future<void> submit() async {
    if (busy || limitReached) return;
    final secret = password.text;
    if (secret.isEmpty || utf8.encode(secret).length > 1024) {
      setState(() => error = 'Enter a password of 1 to 1024 UTF-8 bytes.');
      return;
    }
    if (widget.setup && secret != confirmation.text) {
      setState(() => error = 'The passwords do not match.');
      return;
    }

    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.setup) {
        await lockArchiveChat(widget.chatId, secret);
      } else {
        final remaining = await unlockArchiveChat(
          widget.chatId,
          secret,
          removeLock: widget.action == ChatPasswordAction.remove,
        );
        if (!mounted) return;
        if (remaining != null) {
          password.clear();
          setState(() {
            limitReached = remaining == 0;
            error = limitReached
                ? 'No attempts left today. Try again tomorrow.'
                : 'Incorrect password. $remaining ${remaining == 1 ? 'attempt' : 'attempts'} left today.';
          });
          if (!limitReached) passwordFocus.requestFocus();
          return;
        }
      }
      if (mounted) {
        password.clear();
        confirmation.clear();
        Navigator.of(context).pop(true);
      }
    } on Exception {
      if (mounted) setState(() => error = 'The password could not be checked or saved. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    passwordFocus.dispose();
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      title: Text(switch (widget.action) {
        ChatPasswordAction.lock => 'Lock chat',
        ChatPasswordAction.open => 'Enter password',
        ChatPasswordAction.remove => 'Remove chat lock?',
      }),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.chatName, style: Theme.of(context).textTheme.titleSmall),
          if (widget.setup) ...[
            const SizedBox(height: 8),
            const Text('Keep this password. It cannot be recovered.'),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: password,
            focusNode: passwordFocus,
            autofocus: true,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            enabled: !limitReached,
            decoration: const InputDecoration(labelText: 'Password'),
            textInputAction: widget.setup ? TextInputAction.next : TextInputAction.done,
            onSubmitted: widget.setup ? null : (_) => submit(),
          ),
          if (widget.setup) ...[
            const SizedBox(height: 12),
            TextField(
              controller: confirmation,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Confirm password'),
              onSubmitted: (_) => submit(),
            ),
          ],
          if (error case final message?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(liveRegion: true, child: Text(message)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(false),
          child: Text(limitReached ? 'Close' : 'Cancel'),
        ),
        FilledButton(
          onPressed: busy || limitReached ? null : submit,
          child: Text(switch (widget.action) {
            ChatPasswordAction.lock => 'Lock chat',
            ChatPasswordAction.open => 'Open chat',
            ChatPasswordAction.remove => 'Remove lock',
          }),
        ),
      ],
    ),
  );
}
