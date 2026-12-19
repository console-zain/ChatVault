const chatPasswordAttempts = 3;

String chatAttemptDate(DateTime now) =>
    '${now.year.toString().padLeft(4, '0')}-'
    '${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

int remainingChatAttempts(String? date, int failures, DateTime now) =>
    chatPasswordAttempts - (date == chatAttemptDate(now) ? failures : 0);
