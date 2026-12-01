import 'package:flutter/material.dart';

import '../../data/balances_repository.dart';
import '../../domain/models/member_balance.dart';
import '../../domain/models/settlement_transfer.dart';
import '../../domain/models/suggested_transfer.dart';
import '../../domain/utils/balance_formatter.dart';
import '../screens/transfer_simulation_screen.dart';
import '../theme/balance_theme.dart';

/// Main "Баланс" tab widget ready to be embedded in the trip TabBarView.
class BalancesTab extends StatefulWidget {
  const BalancesTab({
    super.key,
    required this.tripId,
    required this.currentUserId,
    required this.repository,
    this.autoLoad = true,
  });

  final String tripId;
  final String currentUserId;
  final BalancesRepository repository;
  final bool autoLoad;

  @override
  State<BalancesTab> createState() => _BalancesTabState();
}

class _BalancesTabState extends State<BalancesTab> {
  @override
  void initState() {
    super.initState();
    if (widget.autoLoad) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.repository.loadBalances(widget.tripId);
      });
    }
  }

  Future<void> _openTransferScreen(SuggestedTransfer suggestion) async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TransferSimulationScreen(
          tripId: widget.tripId,
          currentUserId: widget.currentUserId,
          suggestion: suggestion,
          repository: widget.repository,
        ),
      ),
    );

    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Перевод отмечен как выполненный'),
        ),
      );
    }
  }

  Future<void> _sendReminder(SuggestedTransfer suggestion) async {
    final ok = await widget.repository.remindTransfer(
      tripId: widget.tripId,
      suggestion: suggestion,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Напоминание отправлено ${suggestion.fromUserName}'
              : (widget.repository.errorMessage ?? 'Ошибка отправки'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: BalanceColors.background,
      child: ListenableBuilder(
        listenable: widget.repository,
        builder: (context, _) {
          final repo = widget.repository;

          if (repo.isLoading && repo.memberBalances.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          return RefreshIndicator(
            onRefresh: () => repo.loadBalances(widget.tripId),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (repo.errorMessage != null) ...[
                  _ErrorBanner(message: repo.errorMessage!),
                  const SizedBox(height: 12),
                ],
                const _SectionTitle(title: 'Сводка по участникам'),
                const SizedBox(height: 10),
                if (repo.memberBalances.isEmpty)
                  const _EmptyCard(text: 'Пока нет данных по балансам')
                else
                  ...repo.memberBalances.map(
                    (member) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _MemberBalanceCard(member: member),
                    ),
                  ),
                const SizedBox(height: 16),
                const _SectionTitle(title: 'Кому и сколько перевести'),
                const SizedBox(height: 10),
                if (repo.suggestedTransfers.isEmpty)
                  const _EmptyCard(text: 'Все долги уже урегулированы')
                else
                  ...repo.suggestedTransfers.map((suggestion) {
                    final isCurrentUserDebtor =
                        suggestion.fromUserId == widget.currentUserId;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _SuggestedTransferCard(
                        suggestion: suggestion,
                        isCurrentUserDebtor: isCurrentUserDebtor,
                        isReminding: repo.isReminding(suggestion),
                        onPayTap: () => _openTransferScreen(suggestion),
                        onRemindTap: () => _sendReminder(suggestion),
                      ),
                    );
                  }),
                const SizedBox(height: 16),
                const _SectionTitle(title: 'Переводы'),
                const SizedBox(height: 10),
                if (repo.transfers.isEmpty)
                  const _EmptyCard(text: 'Переводов пока не было')
                else
                  ...repo.transfers.map((transfer) {
                    final canRespond =
                        transfer.toUserId == widget.currentUserId &&
                            transfer.status.isMarkedPaid;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _SettlementTransferCard(
                        transfer: transfer,
                        canRespond: canRespond,
                        isUpdating: repo.isUpdatingTransfer(transfer.id),
                        onConfirm: () => repo.confirmTransfer(transfer.id),
                        onReject: () => repo.rejectTransfer(transfer.id),
                      ),
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: BalanceColors.textPrimary,
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BalanceColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BalanceColors.border),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          color: BalanceColors.textSecondary,
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: BalanceColors.dangerBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        message,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: BalanceColors.dangerText,
        ),
      ),
    );
  }
}

class _MemberBalanceCard extends StatelessWidget {
  const _MemberBalanceCard({required this.member});

  final MemberBalance member;

  @override
  Widget build(BuildContext context) {
    final netColor = member.isCreditor
        ? BalanceColors.successText
        : (member.isDebtor
            ? BalanceColors.dangerText
            : BalanceColors.textSecondary);
    final netBg = member.isCreditor
        ? BalanceColors.successBg
        : (member.isDebtor
            ? BalanceColors.dangerBg
            : BalanceColors.surfaceSecondary);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BalanceColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BalanceColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: BalanceColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Оплатил: ${formatKopecks(member.paidKopecks)} • Должен: ${formatKopecks(member.owedKopecks)}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: BalanceColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: netBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              formatKopecks(member.netBalanceKopecks, showPlus: true),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: netColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestedTransferCard extends StatelessWidget {
  const _SuggestedTransferCard({
    required this.suggestion,
    required this.isCurrentUserDebtor,
    required this.isReminding,
    required this.onPayTap,
    required this.onRemindTap,
  });

  final SuggestedTransfer suggestion;
  final bool isCurrentUserDebtor;
  final bool isReminding;
  final VoidCallback onPayTap;
  final VoidCallback onRemindTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BalanceColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BalanceColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${suggestion.fromUserName} → ${suggestion.toUserName}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: BalanceColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatKopecks(suggestion.amountKopecks),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: BalanceColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (isCurrentUserDebtor)
                Expanded(
                  child: ElevatedButton(
                    onPressed: onPayTap,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BalanceColors.primaryYellow,
                      foregroundColor: BalanceColors.textPrimary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Перевести',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                )
              else
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isReminding ? null : onRemindTap,
                    icon: isReminding
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.notifications_active_outlined,
                            size: 18),
                    label: Text(
                      isReminding ? 'Отправка...' : 'Напомнить',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: BalanceColors.textPrimary,
                      side: const BorderSide(color: BalanceColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettlementTransferCard extends StatelessWidget {
  const _SettlementTransferCard({
    required this.transfer,
    required this.canRespond,
    required this.isUpdating,
    required this.onConfirm,
    required this.onReject,
  });

  final SettlementTransfer transfer;
  final bool canRespond;
  final bool isUpdating;
  final VoidCallback onConfirm;
  final VoidCallback onReject;

  Color get _statusBg {
    switch (transfer.status) {
      case TransferStatus.confirmed:
        return BalanceColors.successBg;
      case TransferStatus.rejected:
        return BalanceColors.dangerBg;
      case TransferStatus.markedPaid:
        return BalanceColors.warningBg;
      case TransferStatus.pending:
        return BalanceColors.surfaceSecondary;
    }
  }

  Color get _statusText {
    switch (transfer.status) {
      case TransferStatus.confirmed:
        return BalanceColors.successText;
      case TransferStatus.rejected:
        return BalanceColors.dangerText;
      case TransferStatus.markedPaid:
        return BalanceColors.warningText;
      case TransferStatus.pending:
        return BalanceColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: BalanceColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BalanceColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                transfer.sticker,
                style: const TextStyle(fontSize: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${transfer.fromUserName} → ${transfer.toUserName}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: BalanceColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      transfer.bank.label,
                      style: const TextStyle(
                        fontSize: 12,
                        color: BalanceColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                formatKopecks(transfer.amountKopecks),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: BalanceColors.textPrimary,
                ),
              ),
            ],
          ),
          if (transfer.comment != null && transfer.comment!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              transfer.comment!,
              style: const TextStyle(
                fontSize: 13,
                color: BalanceColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _statusBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              transfer.status.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _statusText,
              ),
            ),
          ),
          if (canRespond) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: isUpdating ? null : onConfirm,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BalanceColors.successBg,
                      foregroundColor: BalanceColors.successText,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Подтвердить',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: isUpdating ? null : onReject,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: BalanceColors.dangerText,
                      side: const BorderSide(color: BalanceColors.dangerText),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Отклонить',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
