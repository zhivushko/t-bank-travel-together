/// Converts various backend money representations to integer kopecks.
int parseMoneyKopecks(dynamic raw) {
  if (raw is int) return raw;
  if (raw is double) return (raw * 100).round();
  if (raw is String) {
    final normalized = raw.trim().replaceAll(',', '.');
    final asInt = int.tryParse(normalized);
    if (asInt != null) return asInt;
    final asDouble = double.tryParse(normalized);
    if (asDouble != null) return (asDouble * 100).round();
  }
  return 0;
}

/// Formats integer kopecks into Russian ruble string (e.g. `1 250 ₽`).
String formatKopecks(int kopecks, {bool showPlus = false}) {
  final isNegative = kopecks < 0;
  final abs = kopecks.abs();
  final rubles = abs ~/ 100;
  final remKopecks = abs % 100;

  final rublesStr = rubles.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < rublesStr.length; i++) {
    if (i > 0 && (rublesStr.length - i) % 3 == 0) {
      buffer.write(' ');
    }
    buffer.write(rublesStr[i]);
  }

  if (remKopecks > 0) {
    buffer.write(',');
    buffer.write(remKopecks.toString().padLeft(2, '0'));
  }

  final sign = isNegative
      ? '−'
      : (showPlus && kopecks > 0 ? '+' : '');
  return '$sign${buffer.toString()} ₽';
}
