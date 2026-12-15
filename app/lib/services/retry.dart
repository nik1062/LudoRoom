import 'dart:async';

typedef RetryWait = Future<void> Function(Duration delay);

/// Sends something up to [tries] times, with a growing pause between attempts.
///
/// Used for chat: a message is either acknowledged by the server or the player
/// is told it failed — it is never silently dropped. Extracted so the retry
/// behaviour can be unit tested without a socket.
Future<bool> retrySend(
  Future<bool> Function() attempt, {
  int tries = 3,
  void Function(int attempt)? onAttempt,
  RetryWait? wait,
}) async {
  final RetryWait pause = wait ?? (Duration d) => Future<void>.delayed(d);
  for (int i = 1; i <= tries; i++) {
    final bool ok = await attempt();
    if (ok) return true;
    onAttempt?.call(i);
    if (i < tries) {
      await pause(Duration(milliseconds: 300 * i));
    }
  }
  return false;
}
