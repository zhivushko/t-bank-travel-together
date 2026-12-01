import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/expenses/domain/models/dispute.dart';
import 'package:mobile/features/expenses/domain/models/expense.dart';
import 'package:mobile/features/expenses/domain/models/expense_category.dart';
import 'package:mobile/features/expenses/domain/models/expense_member.dart';
import 'package:mobile/features/expenses/domain/models/expense_share.dart';
import 'package:mobile/features/expenses/domain/models/split_type.dart';

void main() {
  group('Expense models JSON serialization', () {
    test('Expense round-trips JSON and computes hasActiveDispute', () {
      final now = DateTime.utc(2026, 5, 14, 12, 30);
      final expense = Expense(
        id: 'exp-1',
        clientTempId: 'tmp-exp-1',
        tripId: 'trip-sochi',
        title: 'Отель Бархатные сезоны',
        amountKopecks: 1200000,
        category: ExpenseCategory.housing,
        payerId: 'u1',
        payerName: 'Вы',
        planEventId: 'ev-1',
        planEventTitle: 'Заселение',
        splitType: SplitType.equal,
        shares: const [
          ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 600000),
          ExpenseShare(userId: 'u2', userName: 'Алексей', amountKopecks: 600000),
        ],
        receiptUrl: 'https://cdn.example.com/receipt.jpg',
        isDisputed: false,
        disputes: [
          Dispute(
            id: 'disp-1',
            clientTempId: 'tmp-disp-1',
            expenseId: 'exp-1',
            openedByUserId: 'u2',
            openedByName: 'Алексей',
            reason: 'Я не жил в этом номере',
            status: DisputeStatus.open,
            createdAt: now,
          ),
        ],
        expenseDate: now,
        createdAt: now,
      );

      final json = expense.toJson();
      final decoded = Expense.fromJson(json);

      expect(decoded.id, 'exp-1');
      expect(decoded.clientTempId, 'tmp-exp-1');
      expect(decoded.amountKopecks, 1200000);
      expect(decoded.category, ExpenseCategory.housing);
      expect(decoded.splitType, SplitType.equal);
      expect(decoded.planEventId, 'ev-1');
      expect(decoded.hasActiveDispute, isTrue);
      expect(decoded.isDisputed, isTrue);
      expect(decoded.disputes, hasLength(1));
      expect(decoded.disputes.first.status, DisputeStatus.open);

      final createPayload = expense.toCreatePayload();
      expect(createPayload['client_temp_id'], 'tmp-exp-1');
      expect(createPayload['amount_kopecks'], 1200000);
      expect(createPayload['category'], 'HOUSING');
      expect(createPayload['split_type'], 'EQUAL');
    });

    test('DisputeStatus parses OPEN, RESOLVED, CANCELLED', () {
      expect(DisputeStatus.fromApi('OPEN'), DisputeStatus.open);
      expect(DisputeStatus.fromApi('RESOLVED'), DisputeStatus.resolved);
      expect(DisputeStatus.fromApi('CANCELLED'), DisputeStatus.cancelled);
    });

    test('PlanEventRef round-trips JSON with client_temp_id', () {
      final event = PlanEventRef(
        clientTempId: 'tmp-ev-1',
        title: 'Экскурсия на Роза Хутор',
        startsAt: DateTime.utc(2026, 5, 15, 10),
        isSynced: false,
      );

      final decoded = PlanEventRef.fromJson(event.toJson());
      expect(decoded, event);
      expect(decoded.effectiveId, 'tmp-ev-1');
      expect(decoded.isSynced, isFalse);
    });
  });
}
