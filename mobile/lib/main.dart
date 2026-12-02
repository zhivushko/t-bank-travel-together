import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api_config.dart';
import 'features/auth/api_client.dart';
import 'features/balances/data/balances_remote_data_source.dart';
import 'features/expenses/expenses.dart';
import 'features/notifications/data/notifications_remote_data_source.dart';
import 'features/notifications/data/notifications_socket_service.dart';
import 'l10n/app_strings.dart';
import 'travel_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final links = AppLinks().uriLinkStream;

  runApp(_TravelAppRoot(links: links, prefs: prefs));
}

class _TravelAppRoot extends StatefulWidget {
  const _TravelAppRoot({
    required this.links,
    required this.prefs,
  });

  final Stream<Uri> links;
  final SharedPreferences prefs;

  @override
  State<_TravelAppRoot> createState() => _TravelAppRootState();
}

class _TravelAppRootState extends State<_TravelAppRoot> {
  late ApiConfig? _apiConfig = ApiConfig.resolve(widget.prefs);

  Future<void> _updateServerUrl(String? rawUrl) async {
    await ApiConfig.saveRawUrl(widget.prefs, rawUrl);
    if (!mounted) return;
    setState(() {
      _apiConfig = rawUrl == null || rawUrl.trim().isEmpty
          ? null
          : ApiConfig.fromRawUrl(rawUrl);
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = _apiConfig;
    if (config != null) {
      return TravelApp(
        key: ValueKey('remote:${config.apiBaseUrl}'),
        links: widget.links,
        prefs: widget.prefs,
        apiConfig: config,
        serverUrl: config.origin,
        onConfigureServerUrl: _updateServerUrl,
      );
    }

    return _DemoTravelAppHost(
      key: const ValueKey('demo'),
      links: widget.links,
      prefs: widget.prefs,
      onConfigureServerUrl: _updateServerUrl,
    );
  }
}

class _DemoTravelAppHost extends StatefulWidget {
  const _DemoTravelAppHost({
    super.key,
    required this.links,
    required this.prefs,
    this.onConfigureServerUrl,
  });

  final Stream<Uri> links;
  final SharedPreferences prefs;
  final Future<void> Function(String? url)? onConfigureServerUrl;

  @override
  State<_DemoTravelAppHost> createState() => _DemoTravelAppHostState();
}

class _DemoTravelAppHostState extends State<_DemoTravelAppHost> {
  final _network = _ToggleableNetworkStatusProvider();
  late final _DemoApiClient _demoApi;
  late final _DemoExpensesRemoteDataSource _demoExpenses;

  @override
  void initState() {
    super.initState();
    _demoApi = _DemoApiClient();
    _demoExpenses = _DemoExpensesRemoteDataSource();
  }

  @override
  void dispose() {
    _network.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TravelApp(
      links: widget.links,
      prefs: widget.prefs,
      apiClient: _demoApi,
      expensesRemote: _demoExpenses,
      balancesRemote: MockBalancesRemoteDataSource(
        currentUserId: 'u1',
        latency: Duration.zero,
      ),
      notificationsRemote: MockNotificationsRemoteDataSource(
        latency: Duration.zero,
      ),
      notificationsSocket: MockNotificationsSocketClient(),
      networkStatus: _network,
      onToggleOffline: () => _network.setOnline(!_network.currentOnline),
      enableDemoQuickLogin: true,
      onConfigureServerUrl: widget.onConfigureServerUrl,
    );
  }
}

class _ToggleableNetworkStatusProvider implements NetworkStatusProvider {
  bool _online = true;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  bool get currentOnline => _online;

  void setOnline(bool value) {
    _online = value;
    _controller.add(value);
  }

  @override
  Future<bool> get isConnected async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  void dispose() {
    _controller.close();
  }
}

class _DemoApiClient extends ApiClient {
  _DemoApiClient() : super('https://demo.local/api/v1');

  int _eventSeq = 10;
  int _tripSeq = 10;
  String _currentUserName = AppStrings.you;

  final List<Json> _trips = [
    {
      'id': 'trip-sochi',
      'title': 'Сочи',
      'description': 'Отпуск у моря и на Роза Хутор',
      'invite_code': 'SOCHI26',
      'status': 'ACTIVE',
      'members_count': 4,
      'total_spent': 1650000,
      'my_balance': 350000,
      'can_complete': true,
      'members': [
        {
          'user': {'id': 'u1', 'name': 'Вы'},
          'role': 'ORGANIZER',
          'status': 'ACTIVE',
        },
        {
          'user': {'id': 'u2', 'name': 'Алексей'},
          'role': 'MEMBER',
          'status': 'ACTIVE',
        },
        {
          'user': {'id': 'u3', 'name': 'Мария'},
          'role': 'MEMBER',
          'status': 'ACTIVE',
        },
        {
          'user': {'id': 'u4', 'name': 'Дмитрий'},
          'role': 'MEMBER',
          'status': 'ACTIVE',
        },
      ],
    },
    {
      'id': 'trip-altai',
      'title': 'Алтай',
      'description': 'Поход и рафтинг',
      'invite_code': 'ALTAI26',
      'status': 'COMPLETED',
      'members_count': 3,
      'total_spent': 2400000,
      'my_balance': 0,
      'can_complete': false,
      'members': [
        {
          'user': {'id': 'u1', 'name': 'Вы'},
          'role': 'ORGANIZER',
          'status': 'ACTIVE',
        },
        {
          'user': {'id': 'u2', 'name': 'Алексей'},
          'role': 'MEMBER',
          'status': 'ACTIVE',
        },
        {
          'user': {'id': 'u3', 'name': 'Мария'},
          'role': 'MEMBER',
          'status': 'ACTIVE',
        },
      ],
    },
  ];

  final Map<String, List<Json>> _eventsByTrip = {
    'trip-sochi': [
      {
        'id': 'ev-1',
        'title': 'Заселение в отель',
        'scheduled_at': '2026-05-14T14:00:00',
        'status_note': 'Бархатные сезоны',
        'planned_cost': 1200000,
      },
      {
        'id': 'ev-2',
        'title': 'Экскурсия на Роза Хутор',
        'scheduled_at': '2026-05-15T10:00:00',
        'status_note': 'Сбор у подъёмника',
        'planned_cost': 450000,
      },
    ],
    'trip-altai': [],
  };

  final Map<String, List<Json>> _planExpensesByTrip = {
    'trip-sochi': [
      {
        'id': 'exp-1',
        'title': 'Отель Бархатные сезоны',
        'amount': 1200000,
        'paid_by': {'id': 'u1'},
        'plan_event_id': 'ev-1',
      },
      {
        'id': 'exp-2',
        'title': 'Ски-пасс Роза Хутор',
        'amount': 450000,
        'paid_by': {'id': 'u2'},
        'plan_event_id': 'ev-2',
      },
    ],
    'trip-altai': [],
  };

  @override
  Future<Json> request(String method, String path, {Json? body}) async {
    if (method == 'POST' && path == '/auth/login') {
      _currentUserName = (body?['name'] as String?) ?? AppStrings.you;
      return {
        'access_token': 'demo-jwt-token',
        'user': {'id': 'u1', 'name': _currentUserName},
      };
    }

    if (method == 'GET' && path == '/users/me') {
      return {'id': 'u1', 'name': _currentUserName};
    }

    if (method == 'GET' && path == '/trips/') {
      return {'items': _trips.map((t) => Json.of(t)).toList()};
    }

    if (method == 'POST' && path == '/trips/') {
      _tripSeq++;
      final id = 'trip-$_tripSeq';
      final created = <String, dynamic>{
        'id': id,
        'title': body?['title'] ?? 'Новая поездка',
        'description': body?['description'],
        'invite_code': 'TRIP$_tripSeq',
        'status': 'ACTIVE',
        'members_count': 1,
        'total_spent': 0,
        'my_balance': 0,
        'can_complete': true,
        'members': [
          {
            'user': {'id': 'u1', 'name': _currentUserName},
            'role': 'ORGANIZER',
            'status': 'ACTIVE',
          },
        ],
      };
      _trips.insert(0, created);
      _eventsByTrip[id] = [];
      _planExpensesByTrip[id] = [];
      return Json.of(created);
    }

    if (method == 'POST' && path.startsWith('/trips/join/')) {
      final code = path.substring('/trips/join/'.length);
      final match = _trips.firstWhere(
        (t) => t['invite_code'] == code,
        orElse: () => _trips.first,
      );
      return Json.of(match);
    }

    final tripMatch = RegExp(r'^/trips/([^/]+)$').firstMatch(path);
    if (method == 'GET' && tripMatch != null) {
      final tripId = tripMatch.group(1)!;
      final trip = _trips.firstWhere(
        (t) => t['id'] == tripId,
        orElse: () => _trips.first,
      );
      return Json.of(trip);
    }

    final completeMatch = RegExp(r'^/trips/([^/]+)/complete$').firstMatch(path);
    if (method == 'POST' && completeMatch != null) {
      final tripId = completeMatch.group(1)!;
      final trip = _trips.firstWhere((t) => t['id'] == tripId);
      trip['status'] = 'COMPLETED';
      trip['can_complete'] = false;
      return Json.of(trip);
    }

    final planMatch = RegExp(r'^/trips/([^/]+)/plan-events/$').firstMatch(path);
    if (planMatch != null) {
      final tripId = planMatch.group(1)!;
      final events = _eventsByTrip.putIfAbsent(tripId, () => []);
      if (method == 'GET') {
        return {'items': events.map((e) => Json.of(e)).toList()};
      }
      if (method == 'POST') {
        _eventSeq++;
        final created = <String, dynamic>{'id': 'ev-$_eventSeq', ...?body};
        events.add(created);
        return Json.of(created);
      }
    }

    final planItemMatch =
        RegExp(r'^/trips/([^/]+)/plan-events/([^/]+)$').firstMatch(path);
    if (planItemMatch != null) {
      final tripId = planItemMatch.group(1)!;
      final eventId = planItemMatch.group(2)!;
      final events = _eventsByTrip.putIfAbsent(tripId, () => []);
      if (method == 'PATCH') {
        final target = events.firstWhere((e) => e['id'] == eventId);
        target.addAll(body ?? const {});
        return Json.of(target);
      }
      if (method == 'DELETE') {
        events.removeWhere((e) => e['id'] == eventId);
        for (final exp in _planExpensesByTrip[tripId] ?? const <Json>[]) {
          if (exp['plan_event_id'] == eventId) {
            exp['plan_event_id'] = null;
          }
        }
        return {};
      }
    }

    final expensesListMatch =
        RegExp(r'^/trips/([^/]+)/expenses/$').firstMatch(path);
    if (method == 'GET' && expensesListMatch != null) {
      final tripId = expensesListMatch.group(1)!;
      final list = _planExpensesByTrip[tripId] ?? const <Json>[];
      return {'items': list.map((e) => Json.of(e)).toList()};
    }

    final expenseLinkMatch =
        RegExp(r'^/trips/([^/]+)/expenses/([^/]+)$').firstMatch(path);
    if (method == 'PATCH' && expenseLinkMatch != null) {
      final tripId = expenseLinkMatch.group(1)!;
      final expenseId = expenseLinkMatch.group(2)!;
      final list = _planExpensesByTrip[tripId] ?? const <Json>[];
      final target = list.firstWhere((e) => e['id'] == expenseId);
      target.addAll(body ?? const {});
      return Json.of(target);
    }

    return {};
  }

  @override
  void close() {}
}

class _DemoExpensesRemoteDataSource implements ExpensesRemoteDataSource {
  int _seq = 100;
  final Map<String, List<Expense>> _byTrip = {
    'trip-sochi': [
      Expense(
        id: 'exp-1',
        clientTempId: 'seed-exp-1',
        tripId: 'trip-sochi',
        title: 'Отель Бархатные сезоны',
        amountKopecks: 1200000,
        category: ExpenseCategory.housing,
        payerId: 'u1',
        payerName: 'Вы',
        planEventId: 'ev-1',
        planEventTitle: 'Заселение в отель',
        splitType: SplitType.equal,
        shares: const [
          ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 300000),
          ExpenseShare(userId: 'u2', userName: 'Алексей', amountKopecks: 300000),
          ExpenseShare(userId: 'u3', userName: 'Мария', amountKopecks: 300000),
          ExpenseShare(userId: 'u4', userName: 'Дмитрий', amountKopecks: 300000),
        ],
        isDisputed: true,
        disputes: [
          Dispute(
            id: 'disp-1',
            clientTempId: 'seed-disp-1',
            expenseId: 'exp-1',
            openedByUserId: 'u2',
            openedByName: 'Алексей',
            reason: 'В чеке была скидка 1 000 ₽ за раннее бронирование',
            status: DisputeStatus.open,
            createdAt: DateTime(2026, 5, 14, 16, 20),
          ),
        ],
        expenseDate: DateTime(2026, 5, 14),
        createdAt: DateTime(2026, 5, 14, 15),
      ),
      Expense(
        id: 'exp-2',
        clientTempId: 'seed-exp-2',
        tripId: 'trip-sochi',
        title: 'Ски-пасс Роза Хутор',
        amountKopecks: 450000,
        category: ExpenseCategory.tickets,
        payerId: 'u2',
        payerName: 'Алексей',
        planEventId: 'ev-2',
        planEventTitle: 'Экскурсия на Роза Хутор',
        splitType: SplitType.equal,
        shares: const [
          ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 150000),
          ExpenseShare(userId: 'u2', userName: 'Алексей', amountKopecks: 150000),
          ExpenseShare(userId: 'u3', userName: 'Мария', amountKopecks: 150000),
        ],
        isDisputed: false,
        expenseDate: DateTime(2026, 5, 15),
        createdAt: DateTime(2026, 5, 15, 10, 30),
      ),
    ],
  };

  List<Expense> _listFor(String tripId) => _byTrip.putIfAbsent(tripId, () => []);

  @override
  Future<List<Expense>> fetchExpenses(String tripId) async {
    return List<Expense>.from(_listFor(tripId));
  }

  @override
  Future<Expense> fetchExpenseDetail(String tripId, String expenseId) async {
    final items = _listFor(tripId);
    return items.firstWhere(
      (item) => item.id == expenseId,
      orElse: () => throw const ExpensesApiException(
        message: 'Расход не найден',
        statusCode: 404,
      ),
    );
  }

  @override
  Future<Expense> createExpense(String tripId, Expense expense) async {
    final items = _listFor(tripId);
    final existingIdx = items.indexWhere(
      (item) => item.clientTempId == expense.clientTempId,
    );
    if (existingIdx >= 0) {
      return items[existingIdx];
    }
    _seq++;
    final created = expense.copyWith(id: 'exp-$_seq', isSynced: true);
    items.insert(0, created);
    return created;
  }

  @override
  Future<Expense> updateExpense(
    String tripId,
    String expenseId,
    Expense expense,
  ) async {
    final items = _listFor(tripId);
    final idx = items.indexWhere((item) => item.id == expenseId);
    final updated = expense.copyWith(id: expenseId, isSynced: true);
    if (idx >= 0) {
      items[idx] = updated;
    }
    return updated;
  }

  @override
  Future<void> deleteExpense(String tripId, String expenseId) async {
    _listFor(tripId).removeWhere((item) => item.id == expenseId);
  }

  @override
  Future<UploadedReceiptResult> uploadReceipt({
    required String filePath,
    List<int>? bytes,
    String? filename,
  }) async {
    _seq++;
    return UploadedReceiptResult(
      url: 'https://demo.local/files/receipt-$_seq.jpg',
      fileId: 'file-$_seq',
    );
  }

  @override
  Future<Dispute> createDispute(
    String tripId,
    String expenseId,
    Dispute dispute,
  ) async {
    _seq++;
    final created = dispute.copyWith(
      id: 'disp-$_seq',
      expenseId: expenseId,
      isSynced: true,
    );
    final list = _listFor(tripId);
    final idx = list.indexWhere((item) => item.id == expenseId);
    if (idx >= 0) {
      final exp = list[idx];
      list[idx] = exp.copyWith(
        isDisputed: true,
        disputes: [...exp.disputes, created],
      );
    }
    return created;
  }

  @override
  Future<Dispute> closeDispute(
    String tripId,
    String expenseId,
    String disputeId, {
    required DisputeStatus status,
    String? resolutionComment,
  }) async {
    final list = _listFor(tripId);
    for (var i = 0; i < list.length; i++) {
      final exp = list[i];
      if (exp.id != expenseId) continue;
      final dIdx = exp.disputes.indexWhere((d) => d.id == disputeId);
      if (dIdx >= 0) {
        final updatedDispute = exp.disputes[dIdx].copyWith(
          status: status,
          resolutionComment: resolutionComment,
          closedAt: DateTime.now(),
          isSynced: true,
        );
        final nextDisputes = List<Dispute>.from(exp.disputes);
        nextDisputes[dIdx] = updatedDispute;
        list[i] = exp.copyWith(
          disputes: nextDisputes,
          isDisputed: nextDisputes.any((d) => d.status.isOpen),
        );
        return updatedDispute;
      }
    }
    return Dispute(
      id: disputeId,
      clientTempId: disputeId,
      openedByUserId: 'u1',
      openedByName: 'Вы',
      reason: '',
      status: status,
      resolutionComment: resolutionComment,
      createdAt: DateTime.now(),
      closedAt: DateTime.now(),
      isSynced: true,
    );
  }

  @override
  Future<PlanEventRef> createPlanEvent(
    String tripId,
    PlanEventRef event,
  ) async {
    _seq++;
    return event.copyWith(id: 'ev-$_seq', isSynced: true);
  }
}
