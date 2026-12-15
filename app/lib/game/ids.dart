import 'dart:math';

/// Collision-resistant ids for anti-replay and de-duplication.
///
/// The server ignores a repeated `moveId` (see SECURITY.md), so every move and
/// roll needs a fresh value. `Random.secure()` keeps them unguessable.
final Random _random = Random.secure();

String newId([String prefix = 'id']) {
  final StringBuffer buffer = StringBuffer(prefix)..write('-');
  for (int i = 0; i < 4; i++) {
    buffer.write(_random.nextInt(0x100000000).toRadixString(16).padLeft(8, '0'));
  }
  return buffer.toString();
}

String newMoveId() => newId('mv');

String newRollId() => newId('rl');
