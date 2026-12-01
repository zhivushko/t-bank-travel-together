import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/expenses/domain/models/expense_member.dart';
import 'package:mobile/features/expenses/domain/utils/split_calculator.dart';

void main() {
  const members = [
    ExpenseMember(id: 'u1', name: 'Вы'),
    ExpenseMember(id: 'u2', name: 'Алексей'),
    ExpenseMember(id: 'u3', name: 'Мария'),
  ];

  group('SplitCalculator.splitEqual', () {
    test('distributes remainder kopecks deterministically and preserves total', () {
      final shares = SplitCalculator.splitEqual(
        totalKopecks: 10000, // 100.00 RUB across 3 -> 3334 + 3333 + 3333
        participants: members,
      );

      expect(shares.map((s) => s.amountKopecks).toList(), [3334, 3333, 3333]);
      expect(
        shares.fold<int>(0, (sum, s) => sum + s.amountKopecks),
        10000,
      );
    });

    test('distributes 2 remainder kopecks when total mod 3 == 2', () {
      final shares = SplitCalculator.splitEqual(
        totalKopecks: 101, // 1.01 RUB -> 34 + 34 + 33 kopecks
        participants: members,
      );

      expect(shares.map((s) => s.amountKopecks).toList(), [34, 34, 33]);
      expect(
        shares.fold<int>(0, (sum, s) => sum + s.amountKopecks),
        101,
      );
    });

    test('handles amount smaller than participant count', () {
      final shares = SplitCalculator.splitEqual(
        totalKopecks: 2,
        participants: members,
      );

      expect(shares.map((s) => s.amountKopecks).toList(), [1, 1, 0]);
      expect(
        shares.fold<int>(0, (sum, s) => sum + s.amountKopecks),
        2,
      );
    });

    test('places priorityUserId first for remainder distribution', () {
      final shares = SplitCalculator.splitEqual(
        totalKopecks: 100,
        participants: members,
        priorityUserId: 'u3',
      );

      expect(shares.first.userId, 'u3');
      expect(shares.first.amountKopecks, 34);
      expect(shares[1].amountKopecks, 33);
      expect(shares[2].amountKopecks, 33);
    });

    test('throws on empty participants or negative amount', () {
      expect(
        () => SplitCalculator.splitEqual(totalKopecks: 100, participants: []),
        throwsArgumentError,
      );
      expect(
        () => SplitCalculator.splitEqual(
          totalKopecks: -1,
          participants: members,
        ),
        throwsArgumentError,
      );
    });
  });

  group('SplitCalculator.validateExact', () {
    test('succeeds when exact shares equal total', () {
      final result = SplitCalculator.validateExact(
        totalKopecks: 450000,
        sharesKopecks: {'u1': 200000, 'u2': 150000, 'u3': 100000},
      );

      expect(result.isValid, isTrue);
      expect(result.remainingKopecks, 0);
      expect(result.errorMessage, isNull);
    });

    test('reports positive remaining when under-allocated', () {
      final result = SplitCalculator.validateExact(
        totalKopecks: 450000,
        sharesKopecks: {'u1': 200000, 'u2': 150000},
      );

      expect(result.isValid, isFalse);
      expect(result.remainingKopecks, 100000);
      expect(result.errorMessage, contains('Осталось распределить'));
    });

    test('reports negative remaining when over-allocated', () {
      final result = SplitCalculator.validateExact(
        totalKopecks: 10000,
        sharesKopecks: {'u1': 7000, 'u2': 5000},
      );

      expect(result.isValid, isFalse);
      expect(result.remainingKopecks, -2000);
      expect(result.errorMessage, contains('Превышение суммы'));
    });

    test('rejects negative participant share', () {
      final result = SplitCalculator.validateExact(
        totalKopecks: 10000,
        sharesKopecks: {'u1': 12000, 'u2': -2000},
      );

      expect(result.isValid, isFalse);
      expect(result.errorMessage, contains('отрицательной'));
    });
  });

  group('SplitCalculator formatting and parsing', () {
    test('formats whole rubles and kopecks properly', () {
      expect(SplitCalculator.formatKopecks(450000), '4 500 ₽');
      expect(SplitCalculator.formatKopecks(333334), '3 333,34 ₽');
      expect(SplitCalculator.formatKopecks(50), '0,50 ₽');
      expect(SplitCalculator.formatKopecks(0), '0 ₽');
    });

    test('parses ruble strings with spaces, commas, or dots to kopecks', () {
      expect(SplitCalculator.parseRublesToKopecks('4 500'), 450000);
      expect(SplitCalculator.parseRublesToKopecks('120,5'), 12050);
      expect(SplitCalculator.parseRublesToKopecks('120.34 ₽'), 12034);
      expect(SplitCalculator.parseRublesToKopecks('0'), 0);
      expect(SplitCalculator.parseRublesToKopecks('abc'), isNull);
      expect(SplitCalculator.parseRublesToKopecks('10.123'), isNull);
    });
  });
}
