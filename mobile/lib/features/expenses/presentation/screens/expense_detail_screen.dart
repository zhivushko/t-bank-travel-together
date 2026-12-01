import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../theme/travel_theme.dart';
import '../../data/expenses_repository.dart';
import '../../domain/models/dispute.dart';
import '../../domain/models/expense.dart';
import '../../domain/utils/split_calculator.dart';
import '../widgets/expense_ui_helpers.dart';
import 'create_dispute_screen.dart';

class ExpenseDetailScreen extends StatefulWidget {
  const ExpenseDetailScreen({
    super.key,
    required this.tripId,
    required this.initialExpense,
    required this.repository,
    required this.currentUserId,
    required this.currentUserName,
    this.canManageDisputes = true,
    this.onEditTap,
  });

  final String tripId;
  final Expense initialExpense;
  final ExpensesRepository repository;
  final String currentUserId;
  final String currentUserName;
  final bool canManageDisputes;
  final Future<Expense?> Function(Expense expense)? onEditTap;

  @override
  State<ExpenseDetailScreen> createState() => _ExpenseDetailScreenState();
}

class _ExpenseDetailScreenState extends State<ExpenseDetailScreen> {
  late Expense _expense;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _expense = widget.initialExpense;
    widget.repository.addListener(_syncFromCache);
    if (_expense.id != null) {
      unawaited(_refreshDetail(_expense.id!));
    }
  }

  Future<void> _refreshDetail(String expenseId) async {
    try {
      final detailed = await widget.repository.getExpenseDetail(
        widget.tripId,
        expenseId,
      );
      if (!mounted || detailed == null) return;
      setState(() {
        _expense = detailed;
      });
    } catch (_) {
      return;
    }
  }

  @override
  void dispose() {
    widget.repository.removeListener(_syncFromCache);
    super.dispose();
  }

  void _syncFromCache() {
    if (!mounted) return;
    final list = widget.repository.getCachedExpenses(widget.tripId);
    final match = list.where(
      (item) =>
          (item.id != null && item.id == _expense.id) ||
          item.clientTempId == _expense.clientTempId,
    );
    if (match.isNotEmpty) {
      setState(() {
        _expense = match.first;
      });
    }
  }

  Future<void> _handleEdit() async {
    final editFn = widget.onEditTap;
    if (editFn == null) return;
    final updated = await editFn(_expense);
    if (!mounted || updated == null) return;
    setState(() {
      _expense = updated;
    });
  }

  Future<void> _openDisputeFlow() async {
    final dispute = await Navigator.of(context).push<Dispute>(
      MaterialPageRoute(
        builder: (_) => CreateDisputeScreen(
          expense: _expense,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
        ),
      ),
    );
    if (!mounted || dispute == null) return;

    setState(() => _busy = true);
    try {
      final updated = await widget.repository.openDispute(
        widget.tripId,
        expense: _expense,
        dispute: dispute,
      );
      if (!mounted) return;
      setState(() {
        _expense = updated;
      });
      _showMessage(
        updated.disputes.last.isSynced
            ? AppStrings.disputeOpened
            : AppStrings.disputeQueued,
      );
    } catch (e) {
      if (mounted) _showMessage(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _closeDisputeFlow(
    Dispute dispute,
    DisputeStatus targetStatus,
  ) async {
    final comment = await _askResolutionComment(targetStatus);
    if (!mounted || comment == null) return;

    setState(() => _busy = true);
    try {
      final updated = await widget.repository.closeDispute(
        widget.tripId,
        expense: _expense,
        dispute: dispute,
        status: targetStatus,
        resolutionComment: comment.isEmpty ? null : comment,
      );
      if (!mounted) return;
      setState(() {
        _expense = updated;
      });
      final label = targetStatus == DisputeStatus.resolved
          ? AppStrings.disputeResolvedMessage
          : AppStrings.disputeCancelledMessage;
      _showMessage(label);
    } catch (e) {
      if (mounted) _showMessage(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askResolutionComment(DisputeStatus status) async {
    final controller = TextEditingController();
    final isResolve = status == DisputeStatus.resolved;

    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            isResolve
                ? AppStrings.resolveDisputeTitle
                : AppStrings.cancelDisputeTitle,
          ),
          content: TextField(
            controller: controller,
            maxLines: 3,
            minLines: 2,
            decoration: const InputDecoration(
              hintText: AppStrings.resolutionCommentHint,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(AppStrings.back),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(
                isResolve
                    ? AppStrings.resolveAction
                    : AppStrings.cancelDisputeAction,
              ),
            ),
          ],
        );
      },
    );
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  void _openReceiptPreview() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: _ReceiptImage(
                  localPath: _expense.localReceiptPath,
                  networkUrl: _expense.receiptUrl,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final openDisputesCount =
        _expense.disputes.where((d) => d.status.isOpen).length;

    return Scaffold(
      backgroundColor: TravelColors.background,
      appBar: AppBar(
        title: const Text(AppStrings.expenseDetailsTitle),
        actions: [
          if (widget.onEditTap != null)
            IconButton(
              onPressed: _busy ? null : _handleEdit,
              tooltip: AppStrings.edit,
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text(
            SplitCalculator.formatKopecks(_expense.amountKopecks),
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: TravelColors.text,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _expense.title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: TravelColors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            AppStrings.paidBySubtitle(
              _expense.category.label,
              ExpenseUiHelpers.formatShortDate(_expense.expenseDate),
              _expense.payerName,
            ),
            style: const TextStyle(
              fontSize: 13,
              color: TravelColors.secondaryText,
            ),
          ),
          if (_expense.planEventTitle != null &&
              _expense.planEventTitle!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: TravelDecorations.card(radius: TravelRadii.badge),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.event_outlined,
                      size: 15,
                      color: TravelColors.secondaryText,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _expense.planEventTitle!,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: TravelColors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (_expense.hasActiveDispute) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: TravelDecorations.card(
                color: TravelColors.warningBackground,
                borderColor: TravelColors.warningBorder,
                radius: TravelRadii.button,
              ),
              child: Row(
                children: [
                  const Text('⚠️', style: TextStyle(fontSize: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      AppStrings.openDisputesBanner(openDisputesCount),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: TravelColors.warning,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (!_expense.isSynced) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: TravelColors.offlinePillBackground,
                borderRadius: BorderRadius.circular(TravelRadii.field),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.cloud_upload_outlined,
                    size: 17,
                    color: TravelColors.yellow,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      AppStrings.offlineExpenseNotice,
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          _ReceiptSection(
            expense: _expense,
            onPreviewTap: _expense.hasReceipt ? _openReceiptPreview : null,
          ),
          const SizedBox(height: 16),
          _SharesSection(expense: _expense),
          const SizedBox(height: 16),
          _DisputesSection(
            disputes: _expense.disputes,
            busy: _busy,
            canManageDisputes: widget.canManageDisputes,
            onResolve: (dispute) =>
                _closeDisputeFlow(dispute, DisputeStatus.resolved),
            onCancel: (dispute) =>
                _closeDisputeFlow(dispute, DisputeStatus.cancelled),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: OutlinedButton(
            onPressed: _busy ? null : _openDisputeFlow,
            child: const Text(AppStrings.disputeExpenseAction),
          ),
        ),
      ),
    );
  }
}

class _ReceiptSection extends StatelessWidget {
  const _ReceiptSection({
    required this.expense,
    this.onPreviewTap,
  });

  final Expense expense;
  final VoidCallback? onPreviewTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: TravelDecorations.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            AppStrings.receiptTitle,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: TravelColors.text,
            ),
          ),
          const SizedBox(height: 12),
          if (!expense.hasReceipt)
            Container(
              height: 92,
              width: double.infinity,
              decoration: BoxDecoration(
                color: TravelColors.secondarySurface,
                borderRadius: BorderRadius.circular(TravelRadii.field),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    color: TravelColors.secondaryText,
                  ),
                  SizedBox(height: 6),
                  Text(
                    AppStrings.noReceiptAttached,
                    style: TextStyle(
                      fontSize: 13,
                      color: TravelColors.secondaryText,
                    ),
                  ),
                ],
              ),
            )
          else
            GestureDetector(
              onTap: onPreviewTap,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(TravelRadii.field),
                child: SizedBox(
                  height: 160,
                  width: double.infinity,
                  child: _ReceiptImage(
                    localPath: expense.localReceiptPath,
                    networkUrl: expense.receiptUrl,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReceiptImage extends StatelessWidget {
  const _ReceiptImage({
    this.localPath,
    this.networkUrl,
    required this.fit,
  });

  final String? localPath;
  final String? networkUrl;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (localPath != null && localPath!.isNotEmpty) {
      final file = File(localPath!);
      if (file.existsSync()) {
        return Image.file(file, fit: fit);
      }
    }
    if (networkUrl != null && networkUrl!.isNotEmpty) {
      return Image.network(
        networkUrl!,
        fit: fit,
        errorBuilder: (_, _, _) => _fallback(),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    return Container(
      color: TravelColors.secondarySurface,
      child: const Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: TravelColors.secondaryText,
          size: 32,
        ),
      ),
    );
  }
}

class _SharesSection extends StatelessWidget {
  const _SharesSection({required this.expense});

  final Expense expense;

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
              const Expanded(
                child: Text(
                  AppStrings.sharesTitle,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: TravelColors.text,
                  ),
                ),
              ),
              Text(
                expense.splitType.label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: TravelColors.secondaryText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < expense.shares.length; i++) ...[
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: TravelColors.secondarySurface,
                  child: Text(
                    expense.shares[i].userName.isNotEmpty
                        ? expense.shares[i].userName[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: TravelColors.text,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        expense.shares[i].userName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: TravelColors.text,
                        ),
                      ),
                      if (expense.shares[i].userId == expense.payerId)
                        const Text(
                          AppStrings.payerTag,
                          style: TextStyle(
                            fontSize: 12,
                            color: TravelColors.success,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  SplitCalculator.formatKopecks(
                    expense.shares[i].amountKopecks,
                  ),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: TravelColors.text,
                  ),
                ),
              ],
            ),
            if (i < expense.shares.length - 1) const Divider(height: 20),
          ],
        ],
      ),
    );
  }
}

class _DisputesSection extends StatelessWidget {
  const _DisputesSection({
    required this.disputes,
    required this.busy,
    required this.canManageDisputes,
    required this.onResolve,
    required this.onCancel,
  });

  final List<Dispute> disputes;
  final bool busy;
  final bool canManageDisputes;
  final ValueChanged<Dispute> onResolve;
  final ValueChanged<Dispute> onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: TravelDecorations.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppStrings.disputesCountTitle(disputes.length),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: TravelColors.text,
            ),
          ),
          const SizedBox(height: 12),
          if (disputes.isEmpty)
            const Text(
              AppStrings.noDisputes,
              style: TextStyle(
                fontSize: 13,
                color: TravelColors.secondaryText,
              ),
            )
          else
            for (var i = 0; i < disputes.length; i++) ...[
              _DisputeCard(
                dispute: disputes[i],
                busy: busy,
                canManageDisputes: canManageDisputes,
                onResolve: () => onResolve(disputes[i]),
                onCancel: () => onCancel(disputes[i]),
              ),
              if (i < disputes.length - 1) const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _DisputeCard extends StatelessWidget {
  const _DisputeCard({
    required this.dispute,
    required this.busy,
    required this.canManageDisputes,
    required this.onResolve,
    required this.onCancel,
  });

  final Dispute dispute;
  final bool busy;
  final bool canManageDisputes;
  final VoidCallback onResolve;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final Color statusBg;
    final Color statusFg;
    switch (dispute.status) {
      case DisputeStatus.open:
        statusBg = TravelColors.warningBackground;
        statusFg = TravelColors.warning;
      case DisputeStatus.resolved:
        statusBg = TravelColors.successBackground;
        statusFg = TravelColors.success;
      case DisputeStatus.cancelled:
        statusBg = TravelColors.secondarySurface;
        statusFg = TravelColors.secondaryText;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: TravelDecorations.card(
        color: TravelColors.background,
        radius: TravelRadii.field,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  dispute.openedByName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: TravelColors.text,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  dispute.status.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            ExpenseUiHelpers.formatDateTime(dispute.createdAt),
            style: const TextStyle(
              fontSize: 12,
              color: TravelColors.secondaryText,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            dispute.reason,
            style: const TextStyle(
              fontSize: 14,
              color: TravelColors.text,
            ),
          ),
          if (dispute.resolutionComment != null &&
              dispute.resolutionComment!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              AppStrings.resolutionLine(dispute.resolutionComment!),
              style: const TextStyle(
                fontSize: 13,
                color: TravelColors.secondaryText,
              ),
            ),
          ],
          if (!dispute.isSynced) ...[
            const SizedBox(height: 6),
            const Text(
              AppStrings.pendingSyncBadge,
              style: TextStyle(
                fontSize: 11,
                color: TravelColors.secondaryText,
              ),
            ),
          ],
          if (dispute.status.isOpen && canManageDisputes) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: OutlinedButton(
                    onPressed: busy ? null : onCancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: TravelColors.text,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 44),
                      side: const BorderSide(color: TravelColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(TravelRadii.chip),
                      ),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        AppStrings.cancel,
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: ElevatedButton(
                    onPressed: busy ? null : onResolve,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TravelColors.yellow,
                      foregroundColor: TravelColors.text,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 44),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(TravelRadii.chip),
                      ),
                    ),
                    child: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        AppStrings.resolveAction,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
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
