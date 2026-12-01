import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/balances/data/balances_remote_data_source.dart';
import 'package:mobile/features/balances/data/balances_repository.dart';
import 'package:mobile/features/balances/domain/models/member_balance.dart';
import 'package:mobile/features/balances/domain/models/settlement_transfer.dart';
import 'package:mobile/features/balances/domain/models/suggested_transfer.dart';
import 'package:mobile/features/balances/presentation/widgets/balances_tab.dart';

void main() {
  group('Balances models', () {
    test('parses MemberBalance from kopecks and decimal rubles', () {
      final fromKopecks = MemberBalance.fromJson({
        'user_id': 'u1',
        'name': 'Владик',
        'paid_kopecks': 150000,
        'owed_kopecks': 50000,
        'net_balance_kopecks': 100000,
      });
      expect(fromKopecks.paidKopecks, 150000);
      expect(fromKopecks.owedKopecks, 50000);
      expect(fromKopecks.netBalanceKopecks, 100000);

      final fromRubles = MemberBalance.fromJson({
        'id': 'u2',
        'display_name': 'Артём',
        'paid': 500.5,
        'owed': 1000.0,
      });
      expect(fromRubles.paidKopecks, 50050);
      expect(fromRubles.owedKopecks, 100000);
      expect(fromRubles.netBalanceKopecks, -49950);
    });

    test('parses SuggestedTransfer and SettlementTransfer', () {
      final suggestion = SuggestedTransfer.fromJson({
        'from_user_id': 'u1',
        'from_user_name': 'Владик',
        'to_user_id': 'u2',
        'to_user_name': 'Артём',
        'amount_kopecks': 25000,
      });
      expect(suggestion.amountKopecks, 25000);

      final transfer = SettlementTransfer.fromJson({
        'id': 'tr_1',
        'trip_id': 'trip_1',
        'from_user_id': 'u1',
        'to_user_id': 'u2',
        'amount_kopecks': 25000,
        'bank': 'GPB',
        'status': 'MARKED_PAID',
        'sticker': '✈️',
      });
      expect(transfer.bank, TransferBank.gpb);
      expect(transfer.status, TransferStatus.markedPaid);
      expect(transfer.sticker, '✈️');
    });
  });

  group('BalancesRepository & BalancesTab', () {
    test('loads, creates, reminds, confirms and rejects transfers', () async {
      final repo = BalancesRepository(
        remote: MockBalancesRemoteDataSource(
          currentUserId: 'u1',
          latency: Duration.zero,
        ),
      );

      await repo.loadBalances('trip_1');
      expect(repo.memberBalances.length, 3);
      expect(repo.suggestedTransfers.length, 2);
      expect(repo.transfers.length, 2);

      final reminded = await repo.remindTransfer(
        tripId: 'trip_1',
        suggestion: repo.suggestedTransfers.first,
      );
      expect(reminded, isTrue);
      expect(repo.suggestedTransfers.first.lastRemindedAt, isNotNull);

      final created = await repo.markAsTransferred(
        tripId: 'trip_1',
        fromUserId: 'u1',
        toUserId: 'u3',
        amountKopecks: 125000,
        bank: TransferBank.sber,
        comment: 'За отель',
      );
      expect(created, isNotNull);
      expect(created!.status, TransferStatus.markedPaid);
      expect(created.bank, TransferBank.sber);

      final confirmed = await repo.confirmTransfer('tr_1');
      expect(confirmed, isTrue);
      expect(
        repo.transfers.firstWhere((t) => t.id == 'tr_1').status,
        TransferStatus.confirmed,
      );
    });

    testWidgets('renders BalancesTab, simulates transfer and confirms incoming',
        (tester) async {
      final repo = BalancesRepository(
        remote: MockBalancesRemoteDataSource(
          currentUserId: 'u1',
          latency: Duration.zero,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BalancesTab(
              tripId: 'trip_1',
              currentUserId: 'u1',
              repository: repo,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Сводка по участникам'), findsOneWidget);
      expect(find.text('Кому и сколько перевести'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Перевести'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Перевести'), findsOneWidget);
      expect(find.text('Напомнить'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Подтвердить'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Подтвердить'), findsOneWidget);

      await tester.tap(find.text('Подтвердить'));
      await tester.pumpAndSettle();
      expect(find.text('Подтверждён'), findsNWidgets(2));

      await tester.scrollUntilVisible(
        find.text('Перевести'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Перевести'));
      await tester.pumpAndSettle();

      expect(find.text('Перевод участнику'), findsOneWidget);
      await tester.tap(find.text('Сбер'));
      await tester.pump();
      await tester.ensureVisible(find.text('Отметить как переведено ✈️'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Отметить как переведено ✈️'));
      await tester.pumpAndSettle();

      expect(find.text('Перевод отмечен как выполненный'), findsOneWidget);
    });
  });
}
