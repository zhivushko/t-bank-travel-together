import 'dart:math';

import '../auth/api_client.dart';

class TripSummary {
  TripSummary.fromJson(Json json)
    : id = json['id'] as String,
      title = json['title'] as String,
      description = json['description'] as String?,
      status = json['status'] as String,
      membersCount = json['members_count'] as int,
      totalSpent = json['total_spent'] as int,
      myBalance = json['my_balance'] as int;

  final String id;
  final String title;
  final String? description;
  final String status;
  final int membersCount;
  final int totalSpent;
  final int myBalance;

  bool get isActive => status == 'ACTIVE';
}

class TripMember {
  TripMember.fromJson(Json json)
    : userId = (json['user'] as Json)['id'] as String,
      name = (json['user'] as Json)['name'] as String,
      role = json['role'] as String,
      status = json['status'] as String;

  final String userId;
  final String name;
  final String role;
  final String status;

  bool get isOrganizer => role == 'ORGANIZER' && status == 'ACTIVE';
}

class TripDetail {
  TripDetail.fromJson(Json json)
    : members = (json['members'] as List)
          .cast<Json>()
          .map(TripMember.fromJson)
          .toList(),
      summary = TripSummary.fromJson({
        ...json,
        'members_count': (json['members'] as List).length,
      }),
      inviteCode = json['invite_code'] as String,
      canComplete = json['can_complete'] as bool;

  final TripSummary summary;
  final List<TripMember> members;
  final String inviteCode;
  final bool canComplete;

  Uri get inviteLink => Uri.https('t-travel.app', '/join/$inviteCode');
}

class PlanEvent {
  PlanEvent.fromJson(Json json)
    : id = json['id'] as String,
      title = json['title'] as String,
      scheduledAt = DateTime.tryParse(json['scheduled_at'] as String? ?? '')
          ?.toLocal(),
      statusNote = json['status_note'] as String?,
      plannedCost = json['planned_cost'] as int?,
      clientTempId = json['client_temp_id'] as String?;

  final String id;
  final String title;
  final DateTime? scheduledAt;
  final String? statusNote;
  final int? plannedCost;
  final String? clientTempId;
}

class PlanExpense {
  PlanExpense.fromJson(Json json)
    : id = json['id'] as String,
      title = json['title'] as String,
      amount = json['amount'] as int,
      payerId = (json['paid_by'] as Json)['id'] as String,
      planEventId = json['plan_event_id'] as String?;

  final String id;
  final String title;
  final int amount;
  final String payerId;
  final String? planEventId;
}

String? inviteCodeFrom(String input) {
  final value = input.trim();
  if (RegExp(r'^[a-zA-Z0-9]{1,32}$').hasMatch(value)) {
    return value.toUpperCase();
  }
  final uri = Uri.tryParse(value.contains('://') ? value : 'https://$value');
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 't-travel.app' ||
      uri.pathSegments.length != 2 ||
      uri.pathSegments.first != 'join') {
    return null;
  }
  final code = uri.pathSegments.last;
  return RegExp(r'^[a-zA-Z0-9]{1,32}$').hasMatch(code)
      ? code.toUpperCase()
      : null;
}

String newPlanTempId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String money(int cents) {
  final absolute = cents.abs();
  final rubles = absolute ~/ 100;
  final remainder = absolute % 100;
  return '${cents < 0 ? '−' : ''}$rubles'
      '${remainder == 0 ? '' : ',${remainder.toString().padLeft(2, '0')}'} ₽';
}

class TripsRepository {
  TripsRepository(this.api);

  final ApiClient api;

  Future<List<T>> _list<T>(String path, T Function(Json) parse) async {
    final response = await api.request('GET', path);
    return (response['items'] as List).cast<Json>().map(parse).toList();
  }

  Future<List<TripSummary>> list() => _list('/trips/', TripSummary.fromJson);

  Future<TripDetail> get(String id) async =>
      TripDetail.fromJson(await api.request('GET', '/trips/$id'));

  Future<TripDetail> create(Json body) async =>
      TripDetail.fromJson(await api.request('POST', '/trips/', body: body));

  Future<TripDetail> join(String code) async =>
      TripDetail.fromJson(await api.request('POST', '/trips/join/$code'));

  Future<TripDetail> complete(String id) async =>
      TripDetail.fromJson(await api.request('POST', '/trips/$id/complete'));

  Future<TripDetail> updateTrip(String id, Json body) async =>
      TripDetail.fromJson(
        await api.request('PATCH', '/trips/$id', body: body),
      );

  Future<void> removeMember(String tripId, String userId) async {
    await api.request('DELETE', '/trips/$tripId/members/$userId');
  }

  Future<List<PlanEvent>> plan(String id) =>
      _list('/trips/$id/plan-events/', PlanEvent.fromJson);

  Future<List<PlanExpense>> expenses(String id) =>
      _list('/trips/$id/expenses/', PlanExpense.fromJson);

  Future<void> saveEvent(String id, String? eventId, Json body) async {
    final base = '/trips/$id/plan-events';
    await api.request(
      eventId == null ? 'POST' : 'PATCH',
      eventId == null ? '$base/' : '$base/$eventId',
      body: body,
    );
  }

  Future<void> deleteEvent(String id, String eventId) async {
    await api.request('DELETE', '/trips/$id/plan-events/$eventId');
  }

  Future<void> linkExpense(String id, String expenseId, String eventId) async {
    await api.request(
      'PATCH',
      '/trips/$id/expenses/$expenseId',
      body: {'plan_event_id': eventId},
    );
  }
}
