import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'features/expenses/expenses.dart';

const String _apiBaseUrl = String.fromEnvironment('API_BASE_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(TravelTogetherApp(prefs: prefs));
}

class TravelTogetherApp extends StatefulWidget {
  const TravelTogetherApp({
    super.key,
    required this.prefs,
  });

  final SharedPreferences prefs;

  @override
  State<TravelTogetherApp> createState() => _TravelTogetherAppState();
}

class _TravelTogetherAppState extends State<TravelTogetherApp> {
  late final _ToggleableNetworkStatusProvider _demoNetwork;
  late final ExpensesRepository _repository;
  final bool _useRemoteApi = _apiBaseUrl.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final localStore = ExpensesLocalStore(widget.prefs);
    _demoNetwork = _ToggleableNetworkStatusProvider();

    if (_useRemoteApi) {
      _repository = ExpensesRepository(
        remote: HttpExpensesRemoteDataSource(baseUrl: _apiBaseUrl),
        localStore: localStore,
      );
    } else {
      _repository = ExpensesRepository(
        remote: _InMemoryDemoRemoteDataSource(),
        localStore: localStore,
        networkStatus: _demoNetwork,
      );
    }
    unawaited(_repository.startAutoSync());
  }

  @override
  void dispose() {
    _repository.dispose();
    _demoNetwork.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Т-Путешествия',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: ExpenseColors.background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: ExpenseColors.primaryYellow,
          surface: ExpenseColors.surface,
        ),
      ),
      home: _TripExpensesPreviewScreen(
        repository: _repository,
        isDemoMode: !_useRemoteApi,
        demoNetwork: _useRemoteApi ? null : _demoNetwork,
      ),
    );
  }
}

class _TripExpensesPreviewScreen extends StatefulWidget {
  const _TripExpensesPreviewScreen({
    required this.repository,
    required this.isDemoMode,
    this.demoNetwork,
  });

  final ExpensesRepository repository;
  final bool isDemoMode;
  final _ToggleableNetworkStatusProvider? demoNetwork;

  @override
  State<_TripExpensesPreviewScreen> createState() =>
      _TripExpensesPreviewScreenState();
}

class _TripExpensesPreviewScreenState
    extends State<_TripExpensesPreviewScreen> {
  static const _tripId = 'trip-sochi';
  static const _currentUserId = 'u1';
  static const _currentUserName = 'Вы';

  static const _members = [
    ExpenseMember(id: 'u1', name: 'Вы'),
    ExpenseMember(id: 'u2', name: 'Алексей'),
    ExpenseMember(id: 'u3', name: 'Мария'),
    ExpenseMember(id: 'u4', name: 'Дмитрий'),
  ];

  static final _planEvents = [
    PlanEventRef(
      id: 'ev-1',
      title: 'Заселение в отель',
      startsAt: DateTime(2026, 5, 14, 14),
    ),
    PlanEventRef(
      id: 'ev-2',
      title: 'Экскурсия на Роза Хутор',
      startsAt: DateTime(2026, 5, 15, 10),
    ),
    PlanEventRef(
      id: 'ev-3',
      title: 'Ужин у моря',
      startsAt: DateTime(2026, 5, 16, 19),
    ),
  ];

  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_onRepoUpdate);
  }

  @override
  void dispose() {
    widget.repository.removeListener(_onRepoUpdate);
    super.dispose();
  }

  void _onRepoUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _openCreateForm() async {
    await Navigator.of(context).push<Expense>(
      MaterialPageRoute(
        builder: (_) => ExpenseFormScreen(
          tripId: _tripId,
          repository: widget.repository,
          members: _members,
          currentUserId: _currentUserId,
          planEvents: _planEvents,
        ),
      ),
    );
  }

  Future<Expense?> _openEditForm(Expense expense) {
    return Navigator.of(context).push<Expense>(
      MaterialPageRoute(
        builder: (_) => ExpenseFormScreen(
          tripId: _tripId,
          repository: widget.repository,
          members: _members,
          currentUserId: _currentUserId,
          planEvents: _planEvents,
          initialExpense: expense,
        ),
      ),
    );
  }

  Future<void> _openDetail(Expense expense) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ExpenseDetailScreen(
          tripId: _tripId,
          initialExpense: expense,
          repository: widget.repository,
          currentUserId: _currentUserId,
          currentUserName: _currentUserName,
          onEditTap: _openEditForm,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = widget.repository.isOnline;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: ExpenseColors.background,
        appBar: AppBar(
          backgroundColor: ExpenseColors.surface,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Сочи',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: ExpenseColors.textPrimary,
                ),
              ),
              Text(
                '14 — 20 мая • 4 участника',
                style: TextStyle(
                  fontSize: 12,
                  color: ExpenseColors.textSecondary,
                ),
              ),
            ],
          ),
          actions: [
            if (widget.isDemoMode && widget.demoNetwork != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ActionChip(
                  avatar: Icon(
                    isOnline ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                    size: 16,
                    color: isOnline
                        ? ExpenseColors.successText
                        : ExpenseColors.dangerText,
                  ),
                  label: Text(
                    isOnline ? 'Онлайн' : 'Оффлайн',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  backgroundColor: ExpenseColors.surfaceSecondary,
                  side: BorderSide.none,
                  onPressed: () {
                    widget.demoNetwork!.setOnline(!isOnline);
                  },
                ),
              ),
          ],
          bottom: const TabBar(
            labelColor: ExpenseColors.textPrimary,
            unselectedLabelColor: ExpenseColors.textSecondary,
            indicatorColor: ExpenseColors.primaryYellow,
            indicatorWeight: 3,
            labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            tabs: [
              Tab(text: 'Расходы'),
              Tab(text: 'Баланс'),
              Tab(text: 'План'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ExpensesTab(
              tripId: _tripId,
              repository: widget.repository,
              onExpenseTap: _openDetail,
              onAddExpenseTap: _openCreateForm,
            ),
            const _PlaceholderTab(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Баланс участников',
              subtitle: 'Экран взаиморасчётов подключается из другой фичи',
            ),
            const _PlaceholderTab(
              icon: Icons.event_note_outlined,
              title: 'План поездки',
              subtitle: 'События плана доступны при привязке в расходах',
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceholderTab extends StatelessWidget {
  const _PlaceholderTab({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: ExpenseColors.textSecondary),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: ExpenseColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: ExpenseColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToggleableNetworkStatusProvider implements NetworkStatusProvider {
  bool _online = true;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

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

class _InMemoryDemoRemoteDataSource implements ExpensesRemoteDataSource {
  int _seq = 100;
  final List<Expense> _items = [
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
  ];

  @override
  Future<List<Expense>> fetchExpenses(String tripId) async {
    return List<Expense>.from(_items);
  }

  @override
  Future<Expense> createExpense(String tripId, Expense expense) async {
    final existingIdx = _items.indexWhere(
      (item) => item.clientTempId == expense.clientTempId,
    );
    if (existingIdx >= 0) {
      return _items[existingIdx];
    }
    _seq++;
    final created = expense.copyWith(id: 'exp-$_seq', isSynced: true);
    _items.insert(0, created);
    return created;
  }

  @override
  Future<Expense> updateExpense(String expenseId, Expense expense) async {
    final idx = _items.indexWhere((item) => item.id == expenseId);
    final updated = expense.copyWith(id: expenseId, isSynced: true);
    if (idx >= 0) {
      _items[idx] = updated;
    }
    return updated;
  }

  @override
  Future<void> deleteExpense(String expenseId) async {
    _items.removeWhere((item) => item.id == expenseId);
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
  Future<Dispute> createDispute(String expenseId, Dispute dispute) async {
    _seq++;
    final created = dispute.copyWith(
      id: 'disp-$_seq',
      expenseId: expenseId,
      isSynced: true,
    );
    final idx = _items.indexWhere((item) => item.id == expenseId);
    if (idx >= 0) {
      final exp = _items[idx];
      _items[idx] = exp.copyWith(
        isDisputed: true,
        disputes: [...exp.disputes, created],
      );
    }
    return created;
  }

  @override
  Future<Dispute> closeDispute(
    String disputeId, {
    required DisputeStatus status,
    String? resolutionComment,
  }) async {
    for (var i = 0; i < _items.length; i++) {
      final exp = _items[i];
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
        _items[i] = exp.copyWith(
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
