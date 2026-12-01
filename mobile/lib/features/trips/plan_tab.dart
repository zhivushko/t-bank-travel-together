import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../theme/travel_theme.dart';
import '../auth/api_client.dart';
import 'trip_widgets.dart';
import 'trips_repository.dart';

class PlanTab extends StatefulWidget {
  const PlanTab({
    super.key,
    required this.repository,
    required this.tripId,
    required this.readOnly,
    required this.userId,
    required this.isOrganizer,
  });

  final TripsRepository repository;
  final String tripId;
  final bool readOnly;
  final String userId;
  final bool isOrganizer;

  @override
  State<PlanTab> createState() => _PlanTabState();
}

class _PlanTabState extends State<PlanTab> {
  late Future<(List<PlanEvent>, List<PlanExpense>)> _data = _load();
  bool _busy = false;

  Future<(List<PlanEvent>, List<PlanExpense>)> _load() => (
    widget.repository.plan(widget.tripId),
    widget.repository.expenses(widget.tripId),
  ).wait;

  Future<void> _refresh() async {
    final data = _load();
    setState(() {
      _data = data;
    });
    try {
      await data;
    } catch (_) {
      return;
    }
  }

  Future<void> _change(Future<bool> Function() action) async {
    if (_busy || widget.readOnly) return;
    setState(() => _busy = true);
    try {
      if (await action() && mounted) await _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _edit([PlanEvent? event]) async =>
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _EventDialog(
          event: event,
          save: (body) =>
              widget.repository.saveEvent(widget.tripId, event?.id, body),
        ),
      ) ??
      false;

  Future<bool> _delete(PlanEvent event) async {
    if (!await confirmAction(
      context,
      AppStrings.deleteEventTitle(event.title),
      AppStrings.delete,
    )) {
      return false;
    }
    await widget.repository.deleteEvent(widget.tripId, event.id);
    return true;
  }

  bool _canLink(PlanExpense expense, PlanEvent event) =>
      expense.planEventId != event.id &&
      (widget.isOrganizer || expense.payerId == widget.userId);

  Future<bool> _link(PlanEvent event, List<PlanExpense> expenses) async {
    final expenseId = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text(AppStrings.linkExpenseTitle),
        children: [
          for (final expense in expenses.where((item) => _canLink(item, event)))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, expense.id),
              child: Text(
                '${expense.title} · ${money(expense.amount)}'
                '${expense.planEventId == null ? '' : AppStrings.moveLinkSuffix}',
              ),
            ),
        ],
      ),
    );
    if (expenseId == null) return false;
    await widget.repository.linkExpense(widget.tripId, expenseId, event.id);
    return true;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        final error = snapshot.error;
        return LoadError(
          error is ParallelWaitError ? AppStrings.planLoadError : error,
          _refresh,
        );
      }
      final (events, expenses) = snapshot.requireData;
      final format = MaterialLocalizations.of(context);
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (!widget.readOnly)
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _change(_edit),
                  icon: const Icon(Icons.add),
                  label: const Text(AppStrings.addEvent),
                ),
              ),
            if (!widget.readOnly) const SizedBox(height: 12),
            if (events.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(AppStrings.planEmpty),
              ),
            for (final event in events)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          backgroundColor: TravelColors.secondarySurface,
                          foregroundColor: TravelColors.text,
                          child: Icon(Icons.event_outlined, size: 20),
                        ),
                        title: Text(
                          event.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        subtitle: Text(
                          [
                            if (event.scheduledAt case final date?)
                              '${format.formatMediumDate(date)} · '
                                  '${format.formatTimeOfDay(TimeOfDay.fromDateTime(date))}',
                            if (event.statusNote case final note?
                                when note.isNotEmpty)
                              note,
                            if (event.plannedCost case final cost?)
                              AppStrings.plannedCost(money(cost)),
                          ].join('\n'),
                        ),
                        trailing: widget.readOnly
                            ? null
                            : PopupMenuButton<String>(
                                enabled: !_busy,
                                onSelected: (choice) => _change(
                                  () => choice == 'edit'
                                      ? _edit(event)
                                      : _delete(event),
                                ),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'edit',
                                    child: Text(AppStrings.edit),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(AppStrings.delete),
                                  ),
                                ],
                              ),
                      ),
                      for (final expense in expenses.where(
                        (item) => item.planEventId == event.id,
                      ))
                        ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              TravelRadii.chip,
                            ),
                          ),
                          tileColor: TravelColors.successBackground,
                          iconColor: TravelColors.success,
                          leading: const Icon(Icons.receipt_long_outlined),
                          title: Text(expense.title),
                          trailing: Text(money(expense.amount)),
                        ),
                      if (!widget.readOnly &&
                          expenses.any((item) => _canLink(item, event)))
                        TextButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _change(() => _link(event, expenses)),
                          icon: const Icon(Icons.link),
                          label: const Text(AppStrings.linkExpenseTitle),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _EventDialog extends StatefulWidget {
  const _EventDialog({required this.event, required this.save});

  final PlanEvent? event;
  final Future<void> Function(Json) save;

  @override
  State<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<_EventDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.event?.title);
  late final _note = TextEditingController(text: widget.event?.statusNote);
  late final _cost = TextEditingController(
    text: widget.event?.plannedCost == null
        ? ''
        : (widget.event!.plannedCost! / 100).toStringAsFixed(2),
  );
  late DateTime? _date = widget.event?.scheduledAt;
  late final _tempId = newPlanTempId();
  bool _busy = false;
  String? _error;

  int? get _cents {
    final value = _cost.text.trim().replaceAll(',', '.');
    if (!RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(value)) return null;
    final parts = value.split('.');
    final cents =
        int.parse(parts.first) * 100 +
        (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
    return cents <= 2147483647 ? cents : null;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date ?? now),
    );
    if (time == null || !mounted) return;
    setState(
      () => _date = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  String _scheduledAt(DateTime date) {
    final offset = date.timeZoneOffset;
    final minutes = offset.inMinutes.abs();
    final hours = (minutes ~/ 60).toString().padLeft(2, '0');
    final remainder = (minutes % 60).toString().padLeft(2, '0');
    return '${date.toIso8601String()}${offset.isNegative ? '-' : '+'}$hours:$remainder';
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save({
        'title': _title.text.trim(),
        'status_note': _note.text.trim(),
        if (_date != null) 'scheduled_at': _scheduledAt(_date!),
        if (_cents != null) 'planned_cost': _cents,
        if (widget.event == null) 'client_temp_id': _tempId,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _cost.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final format = MaterialLocalizations.of(context);
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(
          widget.event == null
              ? AppStrings.newEventTitle
              : AppStrings.editEventTitle,
        ),
        scrollable: true,
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                maxLength: 150,
                decoration: const InputDecoration(
                  labelText: AppStrings.titleLabel,
                ),
                validator: (value) =>
                    value!.trim().isEmpty ? AppStrings.enterTitle : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _note,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: AppStrings.noteLabel,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _cost,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: AppStrings.plannedCostLabel,
                ),
                validator: (value) {
                  if (value!.trim().isEmpty &&
                      widget.event?.plannedCost == null) {
                    return null;
                  }
                  return _cents == null ? AppStrings.invalidPlannedCost : null;
                },
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _busy ? null : _pickDate,
                icon: const Icon(Icons.event_outlined),
                label: Text(
                  _date == null
                      ? AppStrings.pickDateTime
                      : '${format.formatMediumDate(_date!)} · '
                            '${format.formatTimeOfDay(TimeOfDay.fromDateTime(_date!))}',
                ),
              ),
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
            child: Text(_busy ? AppStrings.saving : AppStrings.save),
          ),
        ],
      ),
    );
  }
}
