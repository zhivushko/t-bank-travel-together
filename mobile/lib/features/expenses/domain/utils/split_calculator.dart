import '../models/expense_member.dart';
import '../models/expense_share.dart';

/// Result of validating an [EXACT] split against an expense total.
class ExactSplitValidation {
  const ExactSplitValidation({
    required this.isValid,
    required this.totalKopecks,
    required this.allocatedKopecks,
    required this.remainingKopecks,
    this.errorMessage,
  });

  final bool isValid;
  final int totalKopecks;
  final int allocatedKopecks;

  /// Positive when more needs to be distributed; negative when over-allocated.
  final int remainingKopecks;
  final String? errorMessage;
}

/// Deterministic money math and formatting helpers in integer kopecks.
class SplitCalculator {
  SplitCalculator._();

  /// Divides [totalKopecks] equally across [participants].
  ///
  /// Any remainder kopecks (`totalKopecks % participants.length`) are assigned
  /// `+1` kopeck each to the first `remainder` participants in list order
  /// (or with [priorityUserId] placed first when provided), ensuring the shares
  /// always sum strictly to [totalKopecks].
  static List<ExpenseShare> splitEqual({
    required int totalKopecks,
    required List<ExpenseMember> participants,
    String? priorityUserId,
  }) {
    if (totalKopecks < 0) {
      throw ArgumentError.value(
        totalKopecks,
        'totalKopecks',
        'Total amount cannot be negative',
      );
    }
    if (participants.isEmpty) {
      throw ArgumentError.value(
        participants,
        'participants',
        'At least one participant is required',
      );
    }

    final ordered = List<ExpenseMember>.from(participants);
    if (priorityUserId != null) {
      final index = ordered.indexWhere((member) => member.id == priorityUserId);
      if (index > 0) {
        final prioritized = ordered.removeAt(index);
        ordered.insert(0, prioritized);
      }
    }

    final count = ordered.length;
    final baseShare = totalKopecks ~/ count;
    final remainder = totalKopecks % count;

    final shares = <ExpenseShare>[];
    for (var i = 0; i < count; i++) {
      final member = ordered[i];
      final kopecks = baseShare + (i < remainder ? 1 : 0);
      shares.add(
        ExpenseShare(
          userId: member.id,
          userName: member.name,
          amountKopecks: kopecks,
        ),
      );
    }
    return shares;
  }

  /// Validates user-entered exact amounts in kopecks against [totalKopecks].
  static ExactSplitValidation validateExact({
    required int totalKopecks,
    required Map<String, int> sharesKopecks,
  }) {
    if (totalKopecks <= 0) {
      return ExactSplitValidation(
        isValid: false,
        totalKopecks: totalKopecks,
        allocatedKopecks: 0,
        remainingKopecks: totalKopecks,
        errorMessage: 'Укажите сумму расхода больше 0 ₽',
      );
    }

    var allocated = 0;
    for (final value in sharesKopecks.values) {
      if (value < 0) {
        return ExactSplitValidation(
          isValid: false,
          totalKopecks: totalKopecks,
          allocatedKopecks: allocated,
          remainingKopecks: totalKopecks - allocated,
          errorMessage: 'Доля участника не может быть отрицательной',
        );
      }
      allocated += value;
    }

    final remaining = totalKopecks - allocated;
    if (allocated == 0) {
      return ExactSplitValidation(
        isValid: false,
        totalKopecks: totalKopecks,
        allocatedKopecks: allocated,
        remainingKopecks: remaining,
        errorMessage: 'Укажите долю хотя бы для одного участника',
      );
    }

    if (remaining != 0) {
      final diffFormatted = formatKopecks(remaining.abs());
      final message = remaining > 0
          ? 'Осталось распределить: $diffFormatted'
          : 'Превышение суммы на: $diffFormatted';
      return ExactSplitValidation(
        isValid: false,
        totalKopecks: totalKopecks,
        allocatedKopecks: allocated,
        remainingKopecks: remaining,
        errorMessage: message,
      );
    }

    return ExactSplitValidation(
      isValid: true,
      totalKopecks: totalKopecks,
      allocatedKopecks: allocated,
      remainingKopecks: 0,
    );
  }

  /// Formats kopecks as Russian rubles, e.g. `4 500 ₽` or `3 333,34 ₽`.
  static String formatKopecks(int kopecks, {bool withCurrency = true}) {
    final isNegative = kopecks < 0;
    final absKopecks = kopecks.abs();
    final rubles = absKopecks ~/ 100;
    final remKopecks = absKopecks % 100;

    final rublesFormatted = _formatThousands(rubles);
    final sign = isNegative ? '-' : '';
    final fraction = remKopecks == 0
        ? ''
        : ',${remKopecks.toString().padLeft(2, '0')}';
    final suffix = withCurrency ? ' ₽' : '';
    return '$sign$rublesFormatted$fraction$suffix';
  }

  /// Formats kopecks for numeric text inputs without currency or spaces.
  static String formatKopecksForInput(int kopecks) {
    if (kopecks <= 0) return '';
    final rubles = kopecks ~/ 100;
    final remKopecks = kopecks % 100;
    if (remKopecks == 0) return rubles.toString();
    return '$rubles,${remKopecks.toString().padLeft(2, '0')}';
  }

  /// Parses a ruble string such as `"4 500"`, `"120.5"`, or `"120,34"` into kopecks.
  static int? parseRublesToKopecks(String raw) {
    final cleaned = raw
        .replaceAll('₽', '')
        .replaceAll(RegExp(r'\s+'), '')
        .replaceAll(',', '.');
    if (cleaned.isEmpty) return null;

    final match = RegExp(r'^(\d+)(?:\.(\d*))?$').firstMatch(cleaned);
    if (match == null) return null;

    final wholePart = int.tryParse(match.group(1)!);
    if (wholePart == null) return null;

    final fracRaw = match.group(2) ?? '';
    if (fracRaw.length > 2) return null;

    final fracPadded = fracRaw.padRight(2, '0');
    final fracPart = fracPadded.isEmpty ? 0 : int.parse(fracPadded);
    return wholePart * 100 + fracPart;
  }

  static String _formatThousands(int value) {
    final str = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < str.length; i++) {
      final posFromEnd = str.length - i;
      if (i > 0 && posFromEnd % 3 == 0) {
        buffer.write(' ');
      }
      buffer.write(str[i]);
    }
    return buffer.toString();
  }
}
