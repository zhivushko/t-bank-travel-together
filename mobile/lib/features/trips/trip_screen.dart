import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_strings.dart';
import '../../theme/travel_theme.dart';
import '../auth/auth.dart';
import '../balances/data/balances_repository.dart';
import '../balances/presentation/widgets/balances_tab.dart';
import '../expenses/expenses.dart';
import '../notifications/data/notifications_repository.dart';
import '../notifications/presentation/widgets/notification_bell_button.dart';
import 'plan_tab.dart';
import 'trip_widgets.dart';
import 'trips_repository.dart';

class TripScreen extends StatefulWidget {
  const TripScreen({
    super.key,
    required this.repository,
    required this.tripId,
    required this.user,
    this.expensesRepository,
    this.balancesRepository,
    this.notificationsRepository,
    this.onToggleOffline,
  });

  final TripsRepository repository;
  final String tripId;
  final Traveller user;
  final ExpensesRepository? expensesRepository;
  final BalancesRepository? balancesRepository;
  final NotificationsRepository? notificationsRepository;
  final VoidCallback? onToggleOffline;

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  late Future<TripDetail> _trip = widget.repository.get(widget.tripId);
  bool _completing = false;

  @override
  void initState() {
    super.initState();
    widget.expensesRepository?.addListener(_onDependencyChanged);
  }

  @override
  void dispose() {
    widget.expensesRepository?.removeListener(_onDependencyChanged);
    super.dispose();
  }

  void _onDependencyChanged() {
    if (mounted) setState(() {});
  }

  void _reload() {
    final trip = widget.repository.get(widget.tripId);
    setState(() {
      _trip = trip;
    });
    widget.expensesRepository?.getExpenses(widget.tripId);
    widget.balancesRepository?.loadBalances(widget.tripId);
  }

  void _showError(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _complete() async {
    if (_completing) return;
    if (!await confirmAction(
          context,
          AppStrings.completeTripConfirmTitle,
          AppStrings.completeAction,
        ) ||
        !mounted ||
        _completing) {
      return;
    }
    setState(() => _completing = true);
    try {
      final result = await widget.repository.complete(widget.tripId);
      if (mounted) {
        setState(() {
          _trip = Future.value(result);
        });
      }
    } catch (error) {
      _showError(error);
      if (mounted) _reload();
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  Future<void> _share(BuildContext anchor, TripDetail trip) async {
    try {
      final box = anchor.findRenderObject()! as RenderBox;
      await Share.share(
        AppStrings.shareInviteText(trip.summary.title, trip.inviteLink),
        sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (error) {
      _showError(error);
    }
  }

  List<ExpenseMember> _toExpenseMembers(TripDetail trip) {
    return trip.members
        .map((m) => ExpenseMember(id: m.userId, name: m.name))
        .toList();
  }

  Future<List<PlanEventRef>> _loadPlanEventRefs() async {
    try {
      final events = await widget.repository.plan(widget.tripId);
      return events
          .map(
            (e) => PlanEventRef(
              id: e.id,
              clientTempId: e.clientTempId,
              title: e.title,
              startsAt: e.scheduledAt,
            ),
          )
          .toList();
    } catch (_) {
      return widget.expensesRepository?.getCachedPlanEvents(widget.tripId) ??
          const [];
    }
  }

  Future<void> _openCreateExpense(TripDetail trip) async {
    final expRepo = widget.expensesRepository;
    if (expRepo == null) return;
    final events = await _loadPlanEventRefs();
    if (!mounted) return;
    await Navigator.of(context).push<Expense>(
      MaterialPageRoute(
        builder: (_) => ExpenseFormScreen(
          tripId: widget.tripId,
          repository: expRepo,
          members: _toExpenseMembers(trip),
          currentUserId: widget.user.id,
          planEvents: events,
        ),
      ),
    );
  }

  Future<Expense?> _openEditExpense(TripDetail trip, Expense expense) async {
    final expRepo = widget.expensesRepository;
    if (expRepo == null) return null;
    final events = await _loadPlanEventRefs();
    if (!mounted) return null;
    return Navigator.of(context).push<Expense>(
      MaterialPageRoute(
        builder: (_) => ExpenseFormScreen(
          tripId: widget.tripId,
          repository: expRepo,
          members: _toExpenseMembers(trip),
          currentUserId: widget.user.id,
          planEvents: events,
          initialExpense: expense,
        ),
      ),
    );
  }

  Future<void> _openExpenseDetail(TripDetail trip, Expense expense) async {
    final expRepo = widget.expensesRepository;
    if (expRepo == null) return;
    final organizer = trip.members.any(
      (member) => member.userId == widget.user.id && member.isOrganizer,
    );
    final canEdit =
        trip.summary.isActive &&
        (organizer || expense.payerId == widget.user.id);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ExpenseDetailScreen(
          tripId: widget.tripId,
          initialExpense: expense,
          repository: expRepo,
          currentUserId: widget.user.id,
          currentUserName: widget.user.name,
          canManageDisputes: trip.summary.isActive && organizer,
          onEditTap: canEdit ? (target) => _openEditExpense(trip, target) : null,
        ),
      ),
    );
  }

  void _handleNotificationNavigate(
    BuildContext tabContext,
    String targetType,
    String targetId,
  ) {
    final controller = DefaultTabController.maybeOf(tabContext);
    if (controller == null) return;
    final normalized = targetType.trim().toUpperCase();
    if (normalized == 'TRANSFER' || normalized == 'BALANCE') {
      controller.animateTo(1);
    } else if (normalized == 'PLAN_EVENT' || normalized == 'PLAN') {
      controller.animateTo(2);
    } else if (normalized == 'TRIP') {
      controller.animateTo(3);
    } else {
      controller.animateTo(0);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _trip,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done ||
          snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(title: const Text(AppStrings.tripFallbackTitle)),
          body:
              snapshot.hasError &&
                  snapshot.connectionState == ConnectionState.done
              ? LoadError(snapshot.error, _reload)
              : const Center(child: CircularProgressIndicator()),
        );
      }
      final trip = snapshot.requireData;
      final summary = trip.summary;
      final organizer = trip.members.any(
        (member) => member.userId == widget.user.id && member.isOrganizer,
      );
      final expRepo = widget.expensesRepository;
      final balRepo = widget.balancesRepository;
      final notifRepo = widget.notificationsRepository;

      return DefaultTabController(
        key: ValueKey(summary.status),
        length: 4,
        initialIndex: summary.isActive ? 0 : 3,
        child: Builder(
          builder: (tabContext) => Scaffold(
            appBar: AppBar(
              title: Text(
                summary.isActive ? summary.title : AppStrings.tripResultsTitle,
              ),
              actions: [
                if (widget.onToggleOffline != null && expRepo != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: ActionChip(
                      avatar: Icon(
                        expRepo.isOnline
                            ? Icons.wifi_rounded
                            : Icons.wifi_off_rounded,
                        size: 15,
                        color: expRepo.isOnline
                            ? TravelColors.success
                            : TravelColors.danger,
                      ),
                      label: Text(
                        expRepo.isOnline
                            ? AppStrings.demoOnline
                            : AppStrings.demoOffline,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      backgroundColor: TravelColors.secondarySurface,
                      side: BorderSide.none,
                      onPressed: widget.onToggleOffline,
                    ),
                  ),
                if (notifRepo != null)
                  NotificationBellButton(
                    repository: notifRepo,
                    onNavigate: (type, id) =>
                        _handleNotificationNavigate(tabContext, type, id),
                  ),
                IconButton(
                  tooltip: AppStrings.refreshTrip,
                  onPressed: _completing ? null : _reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  const Tab(text: AppStrings.tabExpenses),
                  const Tab(text: AppStrings.tabBalances),
                  const Tab(text: AppStrings.tabPlan),
                  Tab(
                    text: summary.isActive
                        ? AppStrings.tabOverview
                        : AppStrings.tabResults,
                  ),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                if (expRepo != null)
                  ExpensesTab(
                    tripId: widget.tripId,
                    repository: expRepo,
                    onExpenseTap: (expense) =>
                        _openExpenseDetail(trip, expense),
                    onAddExpenseTap: summary.isActive
                        ? () => _openCreateExpense(trip)
                        : null,
                  )
                else
                  const Center(
                    child: Text(
                      AppStrings.tabExpensesEmptyNoRepo,
                      style: TextStyle(color: TravelColors.secondaryText),
                    ),
                  ),
                if (balRepo != null)
                  BalancesTab(
                    tripId: widget.tripId,
                    currentUserId: widget.user.id,
                    repository: balRepo,
                  )
                else
                  const Center(
                    child: Text(
                      AppStrings.tabBalancesEmptyNoRepo,
                      style: TextStyle(color: TravelColors.secondaryText),
                    ),
                  ),
                PlanTab(
                  repository: widget.repository,
                  tripId: widget.tripId,
                  readOnly: !summary.isActive,
                  userId: widget.user.id,
                  isOrganizer: organizer,
                ),
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!summary.isActive)
                              Text(
                                summary.title,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            if (summary.description case final description?
                                when description.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(description),
                              ),
                            Text(
                              AppStrings.totalSpentLabel,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: TravelColors.secondaryText),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              money(summary.totalSpent),
                              style: Theme.of(context).textTheme.headlineLarge,
                            ),
                            const SizedBox(height: 10),
                            BalanceBadge(summary.myBalance),
                            if (!summary.isActive)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(
                                  summary.status == 'COMPLETED'
                                      ? AppStrings.tripCompletedFull
                                      : AppStrings.tripArchivedFull,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (summary.isActive)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Builder(
                          builder: (anchor) => OutlinedButton.icon(
                            onPressed: _completing
                                ? null
                                : () => _share(anchor, trip),
                            icon: const Icon(Icons.ios_share),
                            label: Text(
                              AppStrings.shareInviteLabel(trip.inviteCode),
                            ),
                          ),
                        ),
                      ),
                    Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
                            child: Text(
                              AppStrings.membersTitle,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          for (final (index, member) in trip.members.indexed) ...[
                            if (index > 0)
                              const Divider(
                                height: 1,
                                indent: 18,
                                endIndent: 18,
                              ),
                            ListTile(
                              leading: CircleAvatar(
                                backgroundColor: TravelColors.secondarySurface,
                                foregroundColor: TravelColors.text,
                                child: Icon(
                                  member.isOrganizer
                                      ? Icons.star_outline
                                      : Icons.person_outline,
                                  size: 20,
                                ),
                              ),
                              title: Text(member.name),
                              subtitle: Text(
                                member.role == 'ORGANIZER'
                                    ? AppStrings.roleOrganizer
                                    : AppStrings.roleMember,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (summary.isActive && organizer) ...[
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: trip.canComplete && !_completing
                            ? _complete
                            : null,
                        child: Text(
                          _completing
                              ? AppStrings.completingTrip
                              : AppStrings.completeTrip,
                        ),
                      ),
                      if (!trip.canComplete)
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(AppStrings.completeTripBlocker),
                        ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
