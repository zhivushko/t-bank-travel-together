import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/core/api_config.dart';
import 'package:mobile/features/balances/data/balances_remote_data_source.dart';
import 'package:mobile/features/balances/domain/models/settlement_transfer.dart';
import 'package:mobile/features/expenses/data/expenses_remote_data_source.dart';
import 'package:mobile/features/expenses/domain/models/dispute.dart';
import 'package:mobile/features/expenses/domain/models/expense.dart';
import 'package:mobile/features/expenses/domain/models/expense_category.dart';
import 'package:mobile/features/expenses/domain/models/expense_member.dart';
import 'package:mobile/features/expenses/domain/models/expense_share.dart';
import 'package:mobile/features/expenses/domain/models/split_type.dart';
import 'package:mobile/features/expenses/domain/utils/temp_id_generator.dart';
import 'package:mobile/features/notifications/data/notifications_remote_data_source.dart';
import 'package:mobile/features/notifications/domain/models/app_notification.dart';

http.Response jsonResponse(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  group('ApiConfig', () {
    test('normalizes Cloudflare Tunnel URL to REST, WS and file URLs', () {
      final config = ApiConfig.fromRawUrl(
        'https://demo-tunnel.trycloudflare.com/api/v1/',
      );
      expect(config.origin, 'https://demo-tunnel.trycloudflare.com');
      expect(
        config.apiBaseUrl,
        'https://demo-tunnel.trycloudflare.com/api/v1',
      );
      expect(
        config.wsNotificationsUrl,
        'wss://demo-tunnel.trycloudflare.com/api/v1/ws/notifications',
      );
      expect(
        config.resolveFileUrl('/static/uploads/abc.jpg'),
        'https://demo-tunnel.trycloudflare.com/static/uploads/abc.jpg',
      );
      expect(
        config.resolveFileUrl('http://localhost:8000/static/uploads/abc.jpg'),
        'https://demo-tunnel.trycloudflare.com/static/uploads/abc.jpg',
      );
      expect(
        ApiConfig.fromRawUrl(
          'https://die-easy-wherever-teachers.trycloudflare.com/api/v1/health/db',
        ).origin,
        'https://die-easy-wherever-teachers.trycloudflare.com',
      );
      expect(
        ApiConfig.defaultBaseUrl,
        'https://die-easy-wherever-teachers.trycloudflare.com',
      );
    });
  });

  group('TempIdGenerator', () {
    test('generates valid UUID v4 strings', () {
      final id = TempIdGenerator.generate(prefix: 'exp');
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(id),
        isTrue,
      );
    });
  });

  group('HttpExpensesRemoteDataSource', () {
    test('serializes and parses backend ExpenseDto and DisputeDto', () async {
      final requests = <({String method, String path, Map<String, dynamic>? body})>[];
      final uuid1 = TempIdGenerator.generate();
      final uuid2 = TempIdGenerator.generate();
      const tripId = '11111111-1111-4111-8111-111111111111';
      const expenseId = '22222222-2222-4222-8222-222222222222';
      const disputeId = '33333333-3333-4333-8333-333333333333';
      const userId = '44444444-4444-4444-8444-444444444444';

      final client = MockClient((request) async {
        final body = request.body.isEmpty
            ? null
            : jsonDecode(request.body) as Map<String, dynamic>;
        requests.add((
          method: request.method,
          path: request.url.path,
          body: body,
        ));

        if (request.method == 'POST' &&
            request.url.path == '/api/v1/trips/$tripId/expenses/') {
          return jsonResponse({
              'id': expenseId,
              'trip_id': tripId,
              'title': 'Билеты на поезд',
              'amount': 500000,
              'category': 'SERVICES',
              'paid_by': {
                'id': userId,
                'phone': '+79990001122',
                'name': 'Влад',
                'created_at': '2026-12-01T10:00:00Z',
              },
              'created_by_user_id': userId,
              'split_type': 'EQUAL',
              'is_disputed': false,
              'receipt_url': '/static/uploads/check.jpg',
              'expense_date': '2026-12-01T12:00:00Z',
              'client_temp_id': uuid1,
              'shares': [
                {'id': 's1', 'user_id': userId, 'user_name': 'Влад', 'amount': 500000},
              ],
              'created_at': '2026-12-01T12:00:00Z',
            }, 201);
        }

        if (request.method == 'GET' &&
            request.url.path == '/api/v1/trips/$tripId/expenses/$expenseId') {
          return jsonResponse({
              'id': expenseId,
              'trip_id': tripId,
              'title': 'Билеты на поезд',
              'amount': 500000,
              'category': 'SERVICES',
              'paid_by': {
                'id': userId,
                'phone': '+79990001122',
                'name': 'Влад',
                'created_at': '2026-12-01T10:00:00Z',
              },
              'created_by_user_id': userId,
              'split_type': 'EQUAL',
              'is_disputed': true,
              'expense_date': '2026-12-01T12:00:00Z',
              'shares': [
                {'id': 's1', 'user_id': userId, 'user_name': 'Влад', 'amount': 500000},
              ],
              'disputes': [
                {
                  'id': disputeId,
                  'expense_id': expenseId,
                  'author': {
                    'id': userId,
                    'phone': '+79990001122',
                    'name': 'Влад',
                    'created_at': '2026-12-01T10:00:00Z',
                  },
                  'comment': 'Сумма выше чека',
                  'status': 'OPEN',
                  'client_temp_id': uuid2,
                  'created_at': '2026-12-01T12:30:00Z',
                  'resolved_at': null,
                },
              ],
              'created_at': '2026-12-01T12:00:00Z',
            });
        }

        if (request.method == 'PATCH' &&
            request.url.path ==
                '/api/v1/trips/$tripId/expenses/$expenseId/disputes/$disputeId') {
          return jsonResponse({
              'id': disputeId,
              'expense_id': expenseId,
              'author': {
                'id': userId,
                'phone': '+79990001122',
                'name': 'Влад',
                'created_at': '2026-12-01T10:00:00Z',
              },
              'comment': 'Сумма выше чека',
              'status': 'RESOLVED',
              'created_at': '2026-12-01T12:30:00Z',
              'resolved_at': '2026-12-01T13:00:00Z',
            });
        }

        if (request.method == 'POST' &&
            request.url.path == '/api/v1/trips/$tripId/plan-events/') {
          return jsonResponse({
              'id': '55555555-5555-4555-8555-555555555555',
              'trip_id': tripId,
              'title': 'Поезд',
              'scheduled_at': '2026-12-01T14:00:00Z',
              'created_by': userId,
              'client_temp_id': uuid2,
              'created_at': '2026-12-01T10:00:00Z',
            }, 201);
        }

        return http.Response('{}', 404);
      });

      final config = ApiConfig.fromRawUrl('https://demo.trycloudflare.com');
      final remote = HttpExpensesRemoteDataSource(
        baseUrl: config.apiBaseUrl,
        client: client,
        authTokenProvider: () async => 'jwt-token',
        urlResolver: config.resolveFileUrl,
      );

      final created = await remote.createExpense(
        tripId,
        Expense(
          clientTempId: uuid1,
          tripId: tripId,
          title: 'Билеты на поезд',
          amountKopecks: 500000,
          category: ExpenseCategory.tickets,
          payerId: userId,
          payerName: 'Влад',
          splitType: SplitType.equal,
          shares: const [
            ExpenseShare(
              userId: userId,
              userName: 'Влад',
              amountKopecks: 500000,
            ),
          ],
          expenseDate: DateTime.utc(2026, 12, 1, 12),
          createdAt: DateTime.utc(2026, 12, 1, 12),
        ),
      );

      expect(created.id, expenseId);
      expect(created.payerId, userId);
      expect(created.payerName, 'Влад');
      expect(created.category, ExpenseCategory.services);
      expect(
        created.receiptUrl,
        'https://demo.trycloudflare.com/static/uploads/check.jpg',
      );
      expect(requests.first.body!['paid_by_user_id'], userId);
      expect(requests.first.body!['amount'], 500000);
      expect(requests.first.body!['category'], 'SERVICES');
      expect(requests.first.body!['shares'], [
        {'user_id': userId, 'amount': 500000},
      ]);

      final detail = await remote.fetchExpenseDetail(tripId, expenseId);
      expect(detail.disputes.length, 1);
      expect(detail.disputes.first.openedByName, 'Влад');
      expect(detail.disputes.first.reason, 'Сумма выше чека');

      final resolved = await remote.closeDispute(
        tripId,
        expenseId,
        disputeId,
        status: DisputeStatus.resolved,
      );
      expect(resolved.status, DisputeStatus.resolved);
      expect(resolved.closedAt, isNotNull);

      final planEvent = await remote.createPlanEvent(
        tripId,
        PlanEventRef(
          clientTempId: uuid2,
          title: 'Поезд',
          startsAt: DateTime.utc(2026, 12, 1, 14),
        ),
      );
      expect(planEvent.startsAt, isNotNull);
      expect(requests.last.path, '/api/v1/trips/$tripId/plan-events/');
      expect(requests.last.body!.containsKey('scheduled_at'), isTrue);
    });
  });

  group('HttpBalancesRemoteDataSource', () {
    test('fetches balances + transfers and posts remind/create/confirm', () async {
      final calls = <({String method, String path, Map<String, dynamic>? body})>[];
      const tripId = '11111111-1111-4111-8111-111111111111';
      const u1 = '22222222-2222-4222-8222-222222222222';
      const u2 = '33333333-3333-4333-8333-333333333333';
      const transferId = '44444444-4444-4444-8444-444444444444';

      final client = MockClient((request) async {
        final body = request.body.isEmpty
            ? null
            : jsonDecode(request.body) as Map<String, dynamic>;
        calls.add((method: request.method, path: request.url.path, body: body));

        if (request.method == 'GET' &&
            request.url.path == '/api/v1/trips/$tripId/balances') {
          return jsonResponse({
              'trip_id': tripId,
              'total_spent': 200000,
              'is_settled': false,
              'has_open_disputes': false,
              'has_pending_transfers': false,
              'member_balances': [
                {
                  'user': {'id': u1, 'name': 'Влад'},
                  'paid_amount': 200000,
                  'share_amount': 100000,
                  'sent_confirmed': 0,
                  'received_confirmed': 0,
                  'net_balance': 100000,
                },
                {
                  'user': {'id': u2, 'name': 'Алина'},
                  'paid_amount': 0,
                  'share_amount': 100000,
                  'sent_confirmed': 0,
                  'received_confirmed': 0,
                  'net_balance': -100000,
                },
              ],
              'suggested_transfers': [
                {
                  'from_user': {'id': u2, 'name': 'Алина'},
                  'to_user': {'id': u1, 'name': 'Влад'},
                  'amount': 100000,
                },
              ],
            });
        }

        if (request.method == 'GET' &&
            request.url.path == '/api/v1/trips/$tripId/transfers') {
          return jsonResponse({
              'items': [
                {
                  'id': transferId,
                  'trip_id': tripId,
                  'from_user': {'id': u2, 'name': 'Алина'},
                  'to_user': {'id': u1, 'name': 'Влад'},
                  'amount': 100000,
                  'bank_hint': 'TBANK',
                  'sticker': '✈️',
                  'status': 'MARKED_PAID',
                  'created_at': '2026-12-01T12:00:00Z',
                },
              ],
            });
        }

        if (request.method == 'POST' &&
            request.url.path == '/api/v1/trips/$tripId/transfers/remind') {
          return http.Response('', 204);
        }

        if (request.method == 'POST' &&
            request.url.path == '/api/v1/trips/$tripId/transfers') {
          return jsonResponse({
              'id': transferId,
              'trip_id': tripId,
              'from_user': {'id': u2, 'name': 'Алина'},
              'to_user': {'id': u1, 'name': 'Влад'},
              'amount': 100000,
              'bank_hint': 'SBER',
              'comment': 'За отель',
              'sticker': '🏖️',
              'status': 'MARKED_PAID',
              'created_at': '2026-12-01T12:05:00Z',
            }, 201);
        }

        if (request.method == 'POST' &&
            request.url.path ==
                '/api/v1/trips/$tripId/transfers/$transferId/confirm') {
          return jsonResponse({
              'id': transferId,
              'trip_id': tripId,
              'from_user': {'id': u2, 'name': 'Алина'},
              'to_user': {'id': u1, 'name': 'Влад'},
              'amount': 100000,
              'bank_hint': 'SBER',
              'status': 'CONFIRMED',
              'created_at': '2026-12-01T12:05:00Z',
              'confirmed_at': '2026-12-01T12:10:00Z',
            });
        }

        return http.Response('{}', 404);
      });

      final remote = HttpBalancesRemoteDataSource(
        baseUrl: 'https://demo.trycloudflare.com/api/v1',
        client: client,
      );

      final summary = await remote.fetchBalances(tripId);
      expect(summary.memberBalances.length, 2);
      expect(summary.memberBalances.first.name, 'Влад');
      expect(summary.memberBalances.first.paidKopecks, 200000);
      expect(summary.memberBalances.first.owedKopecks, 100000);
      expect(summary.suggestedTransfers.single.fromUserName, 'Алина');
      expect(summary.transfers.single.bank, TransferBank.tbank);

      await remote.remindTransfer(
        tripId: tripId,
        fromUserId: u2,
        toUserId: u1,
        amountKopecks: 100000,
      );
      expect(calls.last.path, '/api/v1/trips/$tripId/transfers/remind');
      expect(calls.last.body, {'debtor_user_id': u2, 'amount': 100000});

      final created = await remote.createTransfer(
        tripId: tripId,
        fromUserId: u2,
        toUserId: u1,
        amountKopecks: 100000,
        bank: TransferBank.sber,
        comment: 'За отель',
        sticker: '🏖️',
      );
      expect(created.bank, TransferBank.sber);
      expect(calls.last.body!['bank_hint'], 'SBER');
      expect(calls.last.body!['amount'], 100000);
      expect(calls.last.body!['client_temp_id'], isNotNull);

      final confirmed = await remote.updateTransferStatus(
        tripId: tripId,
        transferId: transferId,
        status: TransferStatus.confirmed,
      );
      expect(confirmed.status, TransferStatus.confirmed);
      expect(confirmed.updatedAt, isNotNull);
    });
  });

  group('Notifications DTO and endpoints', () {
    test('parses NotificationDto text/type and uses POST for markAsRead', () async {
      late String methodUsed;
      late String pathUsed;
      final client = MockClient((request) async {
        methodUsed = request.method;
        pathUsed = request.url.path;
        if (request.method == 'GET') {
          return jsonResponse({
              'unread_count': 1,
              'items': [
                {
                  'id': 'n1',
                  'user_id': 'u1',
                  'trip_id': 't1',
                  'type': 'TRANSFER_MARKED',
                  'target_type': 'TRANSFER',
                  'target_id': 'tr1',
                  'text': 'Алина отметила перевод 1000.00 ₽ как выполненный',
                  'is_read': false,
                  'created_at': '2026-12-01T12:00:00Z',
                },
              ],
            });
        }
        return jsonResponse({
            'id': 'n1',
            'user_id': 'u1',
            'trip_id': 't1',
            'type': 'TRANSFER_MARKED',
            'target_type': 'TRANSFER',
            'target_id': 'tr1',
            'text': 'Алина отметила перевод 1000.00 ₽ как выполненный',
            'is_read': true,
            'created_at': '2026-12-01T12:00:00Z',
          });
      });

      final remote = HttpNotificationsRemoteDataSource(
        baseUrl: 'https://demo.trycloudflare.com/api/v1',
        client: client,
      );
      final list = await remote.fetchNotifications();
      expect(list.single.title, 'Входящий перевод');
      expect(
        list.single.body,
        'Алина отметила перевод 1000.00 ₽ как выполненный',
      );
      expect(list.single.tripId, 't1');

      await remote.markAsRead('n1');
      expect(methodUsed, 'POST');
      expect(pathUsed, '/api/v1/notifications/n1/read');

      final parsedWsPayload = AppNotification.fromJson({
        'id': 'n2',
        'trip_id': 't1',
        'type': 'EXPENSE_ADDED',
        'target_type': 'EXPENSE',
        'target_id': 'e1',
        'text': 'Влад добавил расход «Обед»',
        'is_read': false,
        'created_at': '2026-12-01T12:00:00Z',
      });
      expect(parsedWsPayload.title, 'Новый расход');
      expect(parsedWsPayload.body, 'Влад добавил расход «Обед»');
    });
  });
}
