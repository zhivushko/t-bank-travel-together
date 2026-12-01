import 'package:flutter/material.dart';

import '../auth/auth.dart';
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
  });

  final TripsRepository repository;
  final Traveller user;
  final Future<void> Function() logout;
  final ValueNotifier<String?> invites;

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
      // The list renders the load error and a retry action.
    }
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TripScreen(
          repository: widget.repository,
          tripId: id,
          user: widget.user,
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Мои поездки'),
      actions: [
        IconButton(
          onPressed: _logout,
          tooltip: 'Выйти',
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
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              if (trips.isEmpty)
                const Text('Создайте поездку или вступите по приглашению.'),
              for (final trip in trips)
                Card(
                  child: ListTile(
                    onTap: () => _open(trip.id),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    title: Text(
                      trip.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Участников ${trip.membersCount} · Траты ${money(trip.totalSpent)}',
                          ),
                          if (!trip.isActive)
                            Text(
                              trip.status == 'COMPLETED'
                                  ? 'Завершена'
                                  : 'В архиве',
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
            label: const Text('Создать поездку'),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: () => _form(join: true),
            icon: const Icon(Icons.link),
            label: const Text('Вступить по коду'),
          ),
        ],
      ),
    ),
  );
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
      title: Text(widget.join ? 'Вступить в поездку' : 'Новая поездка'),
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
                labelText: widget.join ? 'Код или ссылка' : 'Название',
              ),
              validator: (value) => widget.join
                  ? inviteCodeFrom(value!) == null
                        ? 'Введите код или ссылку t-travel.app'
                        : null
                  : value!.trim().isEmpty
                  ? 'Введите название'
                  : null,
            ),
            if (!widget.join)
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(labelText: 'Описание'),
                maxLines: 3,
              ),
            if (_error != null) Text(_error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(widget.join ? 'Вступить' : 'Создать'),
        ),
      ],
    ),
  );
}
