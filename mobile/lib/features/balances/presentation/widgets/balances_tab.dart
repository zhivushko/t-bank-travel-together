import 'package:flutter/material.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../theme/travel_theme.dart';
import '../../data/balances_repository.dart';
import '../../domain/models/member_balance.dart';
import '../../domain/models/settlement_transfer.dart';
import '../../domain/models/suggested_transfer.dart';
import '../../domain/utils/balance_formatter.dart';
import '../screens/transfer_simulation_screen.dart';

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
        const SnackBar(content: Text(AppStrings.transferMarkedSuccess)),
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
              ? AppStrings.reminderSent(suggestion.fromUserName)
              : (widget.repository.errorMessage ?? AppStrings.sendError),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: TravelColors.background,
      child: ListenableBuilder(
        listenable: widget.repository,
        builder: (context, _) {
          final repo = widget.repository;

          if (repo.isLoading && repo.memberBalances.isEmpty) {
            return const Center(
              child: CircularProgressIndicator(color: TravelColors.yellow),
            );
          }

          return RefreshIndicator(
            color: TravelColors.text,
            backgroundColor: TravelColors.yellow,
            onRefresh: () => repo.loadBalances(widget.tripId),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (repo.errorMessage != null) ...[
                  _ErrorBanner(message: repo.errorMessage!),
                  const SizedBox(height: 12),
                ],
                const _SectionTitle(title: AppStrings.balancesMembersSection),
                const SizedBox(height: 10),
                if (repo.memberBalances.isEmpty)
                  const _EmptyCard(text: AppStrings.balancesNoData)
                else
                  ...repo.memberBalances.map(
                    (member) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _MemberBalanceCard(member: member),
                    ),
                  ),
                const SizedBox(height: 16),
                const _SectionTitle(
                  title: AppStrings.balancesSuggestionsSection,
                ),
                const SizedBox(height: 10),
                if (repo.suggestedTransfers.isEmpty)
                  const _EmptyCard(text: AppStrings.balancesAllSettled)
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
                const _SectionTitle(title: AppStrings.balancesTransfersSection),
                const SizedBox(height: 10),
                if (repo.transfers.isEmpty)
                  const _EmptyCard(text: AppStrings.balancesNoTransfers)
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
                        onConfirm: () =>
                            repo.confirmTransfer(widget.tripId, transfer.id),
                        onReject: () =>
                            repo.rejectTransfer(widget.tripId, transfer.id),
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
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: TravelColors.text,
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
      decoration: TravelDecorations.card(),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          color: TravelColors.secondaryText,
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
        color: TravelColors.dangerBackground,
        borderRadius: BorderRadius.circular(TravelRadii.field),
      ),
      child: Text(
        message,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: TravelColors.danger,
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
        ? TravelColors.success
        : (member.isDebtor
              ? TravelColors.danger
              : TravelColors.secondaryText);
    final netBg = member.isCreditor
        ? TravelColors.successBackground
        : (member.isDebtor
              ? TravelColors.dangerBackground
              : TravelColors.secondarySurface);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: TravelDecorations.card(),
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
                    color: TravelColors.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  AppStrings.memberPaidAndOwed(
                    formatKopecks(member.paidKopecks),
                    formatKopecks(member.owedKopecks),
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    color: TravelColors.secondaryText,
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
              borderRadius: BorderRadius.circular(TravelRadii.chip),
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
      decoration: TravelDecorations.card(),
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
                    color: TravelColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatKopecks(suggestion.amountKopecks),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: TravelColors.text,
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
                      backgroundColor: TravelColors.yellow,
                      foregroundColor: TravelColors.text,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(TravelRadii.chip),
                      ),
                    ),
                    child: const Text(
                      AppStrings.transferButton,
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
                        : const Icon(
                            Icons.notifications_active_outlined,
                            size: 18,
                          ),
                    label: Text(
                      isReminding
                          ? AppStrings.remindingButton
                          : AppStrings.remindButton,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: TravelColors.secondarySurface,
                      foregroundColor: TravelColors.text,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(TravelRadii.chip),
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
        return TravelColors.successBackground;
      case TransferStatus.rejected:
        return TravelColors.dangerBackground;
      case TransferStatus.markedPaid:
        return TravelColors.warningBackground;
      case TransferStatus.pending:
        return TravelColors.secondarySurface;
    }
  }

  Color get _statusText {
    switch (transfer.status) {
      case TransferStatus.confirmed:
        return TravelColors.success;
      case TransferStatus.rejected:
        return TravelColors.danger;
      case TransferStatus.markedPaid:
        return TravelColors.warning;
      case TransferStatus.pending:
        return TravelColors.secondaryText;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: TravelDecorations.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(transfer.sticker, style: const TextStyle(fontSize: 22)),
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
                        color: TravelColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      transfer.bank.label,
                      style: const TextStyle(
                        fontSize: 12,
                        color: TravelColors.secondaryText,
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
                  color: TravelColors.text,
                ),
              ),
            ],
          ),
          if (transfer.comment != null &&
              transfer.comment!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              transfer.comment!,
              style: const TextStyle(
                fontSize: 13,
                color: TravelColors.secondaryText,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _statusBg,
              borderRadius: BorderRadius.circular(TravelRadii.badge),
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
                      backgroundColor: TravelColors.successBackground,
                      foregroundColor: TravelColors.success,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(TravelRadii.chip),
                      ),
                    ),
                    child: const Text(
                      AppStrings.confirmButton,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: isUpdating ? null : onReject,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: TravelColors.dangerBackground,
                      foregroundColor: TravelColors.danger,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(TravelRadii.chip),
                      ),
                    ),
                    child: const Text(
                      AppStrings.rejectButton,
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
