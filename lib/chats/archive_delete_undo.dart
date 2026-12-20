import 'package:material_ui/material_ui.dart';

Future<bool> confirmDeleteAfterUndoWindow(BuildContext context, String message) async {
  final notice = ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 7),
      persist: false,
      dismissDirection: DismissDirection.none,
      action: SnackBarAction(label: 'Undo', onPressed: () {}),
    ),
  );
  return await notice.closed == SnackBarClosedReason.timeout;
}
