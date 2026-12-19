import 'package:chat_vault/archive/chat_lock_policy.dart';

void main() {
  final today = DateTime(2026, 12, 13, 23, 59);
  final tomorrow = DateTime(2026, 12, 14);
  assert(remainingChatAttempts(null, 0, today) == 3);
  assert(remainingChatAttempts('2026-12-13', 1, today) == 2);
  assert(remainingChatAttempts('2026-12-13', 3, today) == 0);
  assert(remainingChatAttempts('2026-12-13', 3, tomorrow) == 3);
}
