import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../auth/auth.dart';
import 'plan_tab.dart';
import 'trip_widgets.dart';
import 'trips_repository.dart';

class TripScreen extends StatefulWidget {
  const TripScreen({
    super.key,
    required this.repository,
    required this.tripId,
    required this.user,
  });

  final TripsRepository repository;
  final String tripId;
  final Traveller user;

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  late Future<TripDetail> _trip = widget.repository.get(widget.tripId);
  bool _completing = false;

  void _reload() {
    final trip = widget.repository.get(widget.tripId);
    setState(() {
      _trip = trip;
    });
  }

  void _showError(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$error')));
    }
  }

  Future<void> _complete() async {
    if (_completing) return;
    if (!await confirmAction(context, 'Завершить поездку?', 'Завершить') ||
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
        'Приглашение в поездку «${trip.summary.title}»\n${trip.inviteLink}',
        sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (error) {
      _showError(error);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _trip,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done ||
          snapshot.hasError) {
        return Scaffold(
          appBar: AppBar(title: const Text('Поездка')),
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
      return DefaultTabController(
        key: ValueKey(summary.status),
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text(summary.isActive ? summary.title : 'Итоги поездки'),
            actions: [
              IconButton(
                tooltip: 'Обновить поездку',
                onPressed: _completing ? null : _reload,
                icon: const Icon(Icons.refresh),
              ),
            ],
            bottom: TabBar(
              tabs: [
                Tab(text: summary.isActive ? 'Обзор' : 'Итоги'),
                const Tab(text: 'План поездки'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    summary.title,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (summary.description case final description?
                      when description.isNotEmpty)
                    Text(description),
                  if (!summary.isActive)
                    Text(
                      summary.status == 'COMPLETED'
                          ? 'Поездка завершена'
                          : 'Поездка в архиве',
                    ),
                  const SizedBox(height: 12),
                  Text('Всего потрачено ${money(summary.totalSpent)}'),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BalanceBadge(summary.myBalance),
                  ),
                  if (summary.isActive)
                    Builder(
                      builder: (anchor) => OutlinedButton.icon(
                        onPressed: _completing
                            ? null
                            : () => _share(anchor, trip),
                        icon: const Icon(Icons.ios_share),
                        label: Text(
                          'Поделиться приглашением · ${trip.inviteCode}',
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(
                    'Участники',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  for (final member in trip.members)
                    ListTile(
                      leading: Icon(
                        member.isOrganizer
                            ? Icons.star_outline
                            : Icons.person_outline,
                      ),
                      title: Text(member.name),
                      subtitle: Text(
                        member.role == 'ORGANIZER' ? 'Организатор' : 'Участник',
                      ),
                    ),
                  if (summary.isActive && organizer) ...[
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: trip.canComplete && !_completing
                          ? _complete
                          : null,
                      child: Text(
                        _completing ? 'Завершаем…' : 'Завершить поездку',
                      ),
                    ),
                    if (!trip.canComplete)
                      const Text(
                        'Для завершения закройте долги, споры и ожидающие переводы.',
                      ),
                  ],
                ],
              ),
              PlanTab(
                repository: widget.repository,
                tripId: widget.tripId,
                readOnly: !summary.isActive,
                userId: widget.user.id,
                isOrganizer: organizer,
              ),
            ],
          ),
        ),
      );
    },
  );
}
