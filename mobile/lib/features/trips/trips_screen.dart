import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../theme/travel_theme.dart';
import '../auth/auth.dart';
import '../balances/data/balances_repository.dart';
import '../expenses/expenses.dart';
import '../notifications/data/notifications_repository.dart';
import '../notifications/presentation/widgets/notification_bell_button.dart';
import 'trip_screen.dart';
import 'trip_widgets.dart';
import 'trips_repository.dart';

class TripsScreen extends StatefulWidget {
  const TripsScreen({
    super.key,
    required this.repository,
    required this.user,
    required this.logout,
    required this.invites,
    this.expensesRepository,
    this.balancesRepository,
    this.notificationsRepository,
    this.onToggleOffline,
  });

  final TripsRepository repository;
  final Traveller user;
  final Future<void> Function() logout;
  final ValueNotifier<String?> invites;
  final ExpensesRepository? expensesRepository;
  final BalancesRepository? balancesRepository;
  final NotificationsRepository? notificationsRepository;
  final VoidCallback? onToggleOffline;

  @override
  State<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends State<TripsScreen> {
  late Future<List<TripSummary>> _trips = widget.repository.list();
  bool _openingForm = false;

  @override
  void initState() {
    super.initState();
    widget.invites.addListener(_incomingInvite);
    _incomingInvite();
  }

  @override
  void dispose() {
    widget.invites.removeListener(_incomingInvite);
    super.dispose();
  }

  void _incomingInvite() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _openingForm || widget.invites.value == null) return;
      final code = widget.invites.value!;
      widget.invites.value = null;
      _form(join: true, code: code);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _refresh() async {
    final trips = widget.repository.list();
    setState(() {
      _trips = trips;
    });
    try {
      await trips;
    } catch (_) {
      return;
    }
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TripScreen(
          repository: widget.repository,
          tripId: id,
          user: widget.user,
          expensesRepository: widget.expensesRepository,
          balancesRepository: widget.balancesRepository,
          notificationsRepository: widget.notificationsRepository,
          onToggleOffline: widget.onToggleOffline,
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _form({required bool join, String? code}) async {
    if (_openingForm) return;
    _openingForm = true;
    TripDetail? trip;
    try {
      trip = await showDialog<TripDetail>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            _TripDialog(repository: widget.repository, join: join, code: code),
      );
    } finally {
      _openingForm = false;
      if (mounted && widget.invites.value != null) _incomingInvite();
    }
    if (mounted && trip != null) await _open(trip.summary.id);
  }

  Future<void> _logout() async {
    try {
      await widget.logout();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifRepo = widget.notificationsRepository;
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.myTripsTitle),
        actions: [
          if (notifRepo != null) NotificationBellButton(repository: notifRepo),
          IconButton(
            onPressed: _logout,
            tooltip: AppStrings.logout,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: FutureBuilder(
        future: _trips,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) return LoadError(snapshot.error, _refresh);
          final trips = snapshot.requireData;
          return RefreshIndicator(
            color: TravelColors.text,
            backgroundColor: TravelColors.yellow,
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (trips.isEmpty) const Text(AppStrings.tripsEmpty),
                for (final trip in trips)
                  Card(
                    child: ListTile(
                      onTap: () => _open(trip.id),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              trip.title,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: trip.isActive
                                  ? TravelColors.successBackground
                                  : TravelColors.secondarySurface,
                              borderRadius: BorderRadius.circular(
                                TravelRadii.badge,
                              ),
                            ),
                            child: Text(
                              trip.isActive
                                  ? AppStrings.tripActiveBadge
                                  : (trip.status == 'COMPLETED'
                                        ? AppStrings.tripCompleted
                                        : AppStrings.tripArchived),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: trip.isActive
                                    ? TravelColors.success
                                    : TravelColors.secondaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.tripMembersAndSpent(
                                trip.membersCount,
                                money(trip.totalSpent),
                              ),
                            ),
                            const SizedBox(height: 10),
                            BalanceBadge(trip.myBalance),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: () => _form(join: false),
              icon: const Icon(Icons.add),
              label: const Text(AppStrings.createTrip),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () => _form(join: true),
              icon: const Icon(Icons.link),
              label: const Text(AppStrings.joinByCode),
            ),
          ],
        ),
      ),
    );
  }
}

class _TripDialog extends StatefulWidget {
  const _TripDialog({required this.repository, required this.join, this.code});

  final TripsRepository repository;
  final bool join;
  final String? code;

  @override
  State<_TripDialog> createState() => _TripDialogState();
}

class _TripDialogState extends State<_TripDialog> {
  final _form = GlobalKey<FormState>();
  late final _input = TextEditingController(text: widget.code);
  final _description = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final trip = widget.join
          ? await widget.repository.join(inviteCodeFrom(_input.text)!)
          : await widget.repository.create({
              'title': _input.text.trim(),
              if (_description.text.trim().isNotEmpty)
                'description': _description.text.trim(),
            });
      if (mounted) Navigator.pop(context, trip);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(
        widget.join ? AppStrings.joinTripTitle : AppStrings.newTripTitle,
      ),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _input,
              autofocus: widget.code == null,
              maxLength: widget.join ? null : 120,
              decoration: InputDecoration(
                labelText: widget.join
                    ? AppStrings.codeOrLinkLabel
                    : AppStrings.titleLabel,
              ),
              validator: (value) => widget.join
                  ? inviteCodeFrom(value!) == null
                        ? AppStrings.enterCodeOrLink
                        : null
                  : value!.trim().isEmpty
                  ? AppStrings.enterTitle
                  : null,
            ),
            if (!widget.join) ...[
              const SizedBox(height: 10),
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(
                  labelText: AppStrings.descriptionLabel,
                ),
                maxLines: 3,
              ),
            ],
            if (_error != null) Text(_error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text(AppStrings.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(
            widget.join ? AppStrings.joinAction : AppStrings.createAction,
          ),
        ),
      ],
    ),
  );
}
