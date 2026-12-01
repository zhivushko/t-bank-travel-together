import 'package:flutter/foundation.dart';

import '../domain/models/member_balance.dart';
import '../domain/models/settlement_transfer.dart';
import '../domain/models/suggested_transfer.dart';
import 'balances_remote_data_source.dart';

/// State holder for trip balances, transfer suggestions, and settlement history.
class BalancesRepository extends ChangeNotifier {
  BalancesRepository({required this.remote});

  final BalancesRemoteDataSource remote;

  BalancesSummary _summary = const BalancesSummary.empty();
  bool _isLoading = false;
  bool _isSubmittingTransfer = false;
  String? _errorMessage;
  final Set<String> _remindingKeys = {};
  final Set<String> _updatingTransferIds = {};

  BalancesSummary get summary => _summary;
  List<MemberBalance> get memberBalances => _summary.memberBalances;
  List<SuggestedTransfer> get suggestedTransfers => _summary.suggestedTransfers;
  List<SettlementTransfer> get transfers => _summary.transfers;

  bool get isLoading => _isLoading;
  bool get isSubmittingTransfer => _isSubmittingTransfer;
  String? get errorMessage => _errorMessage;

  bool isReminding(SuggestedTransfer suggestion) =>
      _remindingKeys.contains(suggestion.uniqueKey);

  bool isUpdatingTransfer(String transferId) =>
      _updatingTransferIds.contains(transferId);

  Future<void> loadBalances(String tripId) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _summary = await remote.fetchBalances(tripId);
    } on BalancesApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Не удалось загрузить балансы: $e';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> remindTransfer({
    required String tripId,
    required SuggestedTransfer suggestion,
  }) async {
    final key = suggestion.uniqueKey;
    if (_remindingKeys.contains(key)) return false;

    _remindingKeys.add(key);
    _errorMessage = null;
    notifyListeners();

    try {
      await remote.remindTransfer(
        tripId: tripId,
        fromUserId: suggestion.fromUserId,
        toUserId: suggestion.toUserId,
        amountKopecks: suggestion.amountKopecks,
      );
      final updatedSuggestions = _summary.suggestedTransfers.map((item) {
        if (item.uniqueKey == key) {
          return item.copyWith(lastRemindedAt: DateTime.now());
        }
        return item;
      }).toList();
      _summary = _summary.copyWith(suggestedTransfers: updatedSuggestions);
      return true;
    } on BalancesApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Не удалось отправить напоминание: $e';
      return false;
    } finally {
      _remindingKeys.remove(key);
      notifyListeners();
    }
  }

  Future<SettlementTransfer?> markAsTransferred({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountKopecks,
    required TransferBank bank,
    String? comment,
    String sticker = '✈️',
  }) async {
    _isSubmittingTransfer = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final created = await remote.createTransfer(
        tripId: tripId,
        fromUserId: fromUserId,
        toUserId: toUserId,
        amountKopecks: amountKopecks,
        bank: bank,
        comment: comment,
        sticker: sticker,
      );
      _summary = _summary.copyWith(
        transfers: [created, ..._summary.transfers],
      );
      return created;
    } on BalancesApiException catch (e) {
      _errorMessage = e.message;
      return null;
    } catch (e) {
      _errorMessage = 'Не удалось отметить перевод: $e';
      return null;
    } finally {
      _isSubmittingTransfer = false;
      notifyListeners();
    }
  }

  Future<bool> confirmTransfer(String transferId) =>
      _updateStatus(transferId, TransferStatus.confirmed);

  Future<bool> rejectTransfer(String transferId) =>
      _updateStatus(transferId, TransferStatus.rejected);

  Future<bool> _updateStatus(
    String transferId,
    TransferStatus status,
  ) async {
    if (_updatingTransferIds.contains(transferId)) return false;

    _updatingTransferIds.add(transferId);
    _errorMessage = null;
    notifyListeners();

    try {
      final updated = await remote.updateTransferStatus(
        transferId: transferId,
        status: status,
      );
      final nextTransfers = _summary.transfers
          .map((t) => t.id == transferId ? updated : t)
          .toList();
      _summary = _summary.copyWith(transfers: nextTransfers);
      return true;
    } on BalancesApiException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Не удалось обновить статус перевода: $e';
      return false;
    } finally {
      _updatingTransferIds.remove(transferId);
      notifyListeners();
    }
  }
}
