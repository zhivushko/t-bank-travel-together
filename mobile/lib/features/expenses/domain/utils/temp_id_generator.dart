import 'dart:math';

/// Generates unique `client_temp_id` identifiers for offline-first idempotency.
class TempIdGenerator {
  TempIdGenerator._();

  static final Random _random = Random();
  static int _sequence = 0;

  /// Generates a collision-resistant client temporary identifier.
  static String generate({String prefix = 'tmp'}) {
    _sequence = (_sequence + 1) % 1000000;
    final micros = DateTime.now().microsecondsSinceEpoch;
    final rand = _random.nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return '$prefix-$micros-$_sequence-$rand';
  }
}
