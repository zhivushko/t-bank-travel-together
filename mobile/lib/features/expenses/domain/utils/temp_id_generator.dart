import 'dart:math';

class TempIdGenerator {
  TempIdGenerator._();

  static final Random _random = Random();
  static int _sequence = 0;

  static String generate({String prefix = 'tmp'}) {
    _sequence = (_sequence + 1) % 1000000;
    final micros = DateTime.now().microsecondsSinceEpoch;
    final rand = _random.nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return '$prefix-$micros-$_sequence-$rand';
  }
}
