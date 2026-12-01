import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/features/expenses/data/expenses_remote_data_source.dart';
import 'package:mobile/features/expenses/domain/models/dispute.dart';
import 'package:mobile/features/expenses/domain/models/expense.dart';
import 'package:mobile/features/expenses/domain/models/expense_category.dart';
import 'package:mobile/features/expenses/domain/models/expense_share.dart';
import 'package:mobile/features/expenses/domain/models/split_type.dart';

void main() {
  group('HttpExpensesRemoteDataSource', () {
    test('createExpense posts payload with client_temp_id and auth header', () async {
      late http.Request capturedRequest;
      final client = MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode({
            'id': 'srv-exp-1',
            'client_temp_id': 'tmp-exp-1',
            'trip_id': 'trip-1',
            'title': 'Ужин',
            'amount_kopecks': 250000,
            'category': 'FOOD',
            'payer_id': 'u1',
            'payer_name': 'Вы',
            'split_type': 'EQUAL',
            'shares': [
              {'user_id': 'u1', 'user_name': 'Вы', 'amount_kopecks': 125000},
              {'user_id': 'u2', 'user_name': 'Алексей', 'amount_kopecks': 125000},
            ],
            'is_disputed': false,
            'disputes': [],
            'expense_date': '2026-05-14T18:00:00.000Z',
            'created_at': '2026-05-14T18:00:00.000Z',
          }),
          201,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = HttpExpensesRemoteDataSource(
        baseUrl: 'https://api.example.com',
        client: client,
        authTokenProvider: () async => 'jwt-token',
      );

      final draft = Expense(
        clientTempId: 'tmp-exp-1',
        tripId: 'trip-1',
        title: 'Ужин',
        amountKopecks: 250000,
        category: ExpenseCategory.food,
        payerId: 'u1',
        payerName: 'Вы',
        splitType: SplitType.equal,
        shares: const [
          ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 125000),
          ExpenseShare(
            userId: 'u2',
            userName: 'Алексей',
            amountKopecks: 125000,
          ),
        ],
        expenseDate: DateTime.utc(2026, 5, 14, 18),
        createdAt: DateTime.utc(2026, 5, 14, 18),
        isSynced: false,
      );

      final created = await api.createExpense('trip-1', draft);

      expect(capturedRequest.method, 'POST');
      expect(
        capturedRequest.url.toString(),
        'https://api.example.com/trips/trip-1/expenses',
      );
      expect(capturedRequest.headers['Authorization'], 'Bearer jwt-token');
      final sentBody = jsonDecode(capturedRequest.body) as Map<String, dynamic>;
      expect(sentBody['client_temp_id'], 'tmp-exp-1');
      expect(created.id, 'srv-exp-1');
      expect(created.isSynced, isTrue);
    });

    test('uploadReceipt sends multipart POST /files/upload', () async {
      late String capturedMethod;
      late Uri capturedUrl;
      final client = MockClient.streaming((request, bodyStream) async {
        capturedMethod = request.method;
        capturedUrl = request.url;
        await bodyStream.drain<void>();
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              jsonEncode({
                'file_id': 'f-1',
                'url': 'https://cdn.example.com/uploads/receipt.jpg',
              }),
            ),
          ),
          201,
        );
      });

      final api = HttpExpensesRemoteDataSource(
        baseUrl: 'https://api.example.com/',
        client: client,
      );

      final result = await api.uploadReceipt(
        filePath: '/tmp/receipt.jpg',
        bytes: [1, 2, 3, 4],
        filename: 'receipt.jpg',
      );

      expect(capturedMethod, 'POST');
      expect(capturedUrl.toString(), 'https://api.example.com/files/upload');
      expect(result.fileId, 'f-1');
      expect(result.url, 'https://cdn.example.com/uploads/receipt.jpg');
    });

    test('closeDispute sends RESOLVED or CANCELLED and rejects OPEN', () async {
      late Map<String, dynamic> capturedBody;
      final client = MockClient((request) async {
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 'd-1',
            'client_temp_id': 'tmp-d-1',
            'expense_id': 'exp-1',
            'opened_by_user_id': 'u2',
            'opened_by_name': 'Алексей',
            'reason': 'Ошибка суммы',
            'status': 'RESOLVED',
            'resolution_comment': 'Сумма исправлена',
            'created_at': '2026-05-14T18:00:00.000Z',
            'closed_at': '2026-05-14T19:00:00.000Z',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final api = HttpExpensesRemoteDataSource(
        baseUrl: 'https://api.example.com',
        client: client,
      );

      expect(
        () => api.closeDispute('d-1', status: DisputeStatus.open),
        throwsArgumentError,
      );

      final closed = await api.closeDispute(
        'd-1',
        status: DisputeStatus.resolved,
        resolutionComment: 'Сумма исправлена',
      );
      expect(capturedBody['status'], 'RESOLVED');
      expect(capturedBody['resolution_comment'], 'Сумма исправлена');
      expect(closed.status, DisputeStatus.resolved);
    });

    test('marks SocketException as retryable offline error', () async {
      final client = MockClient((_) async {
        throw const SocketException('Network unreachable');
      });
      final api = HttpExpensesRemoteDataSource(
        baseUrl: 'https://api.example.com',
        client: client,
      );

      expect(
        () => api.fetchExpenses('trip-1'),
        throwsA(
          isA<ExpensesApiException>()
              .having((e) => e.isNetworkError, 'isNetworkError', isTrue)
              .having((e) => e.isRetryableOffline, 'isRetryableOffline', isTrue),
        ),
      );
    });
  });
}
