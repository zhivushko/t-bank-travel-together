import 'package:flutter/material.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../theme/travel_theme.dart';
import '../../domain/models/expense.dart';
import '../../domain/utils/split_calculator.dart';
import 'expense_ui_helpers.dart';

class ExpenseCard extends StatelessWidget {
  const ExpenseCard({
    super.key,
    required this.expense,
    required this.onTap,
  });

  final Expense expense;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDisputed = expense.hasActiveDispute;
    final dateText = ExpenseUiHelpers.formatShortDate(expense.expenseDate);

    return Material(
      color: TravelColors.surface,
      borderRadius: BorderRadius.circular(TravelRadii.card),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TravelRadii.card),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: TravelDecorations.card(
            borderColor: isDisputed
                ? TravelColors.warningBorder.withValues(alpha: 0.7)
                : TravelColors.border,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: ExpenseUiHelpers.categoryBgColor(expense.category),
                      borderRadius: BorderRadius.circular(TravelRadii.chip),
                    ),
                    child: Icon(
                      ExpenseUiHelpers.categoryIcon(expense.category),
                      color: ExpenseUiHelpers.categoryIconColor(
                        expense.category,
                      ),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                expense.title,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: TravelColors.text,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              SplitCalculator.formatKopecks(
                                expense.amountKopecks,
                              ),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: TravelColors.text,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${expense.category.label} • $dateText • ${expense.payerName}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: TravelColors.secondaryText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (expense.planEventTitle != null ||
                  expense.hasReceipt ||
                  isDisputed ||
                  !expense.isSynced) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (isDisputed)
                      const _StatusBadge(
                        text: AppStrings.disputedBadge,
                        backgroundColor: TravelColors.warningBackground,
                        borderColor: TravelColors.warningBorder,
                        textColor: TravelColors.warning,
                      ),
                    if (!expense.isSynced)
                      const _StatusBadge(
                        icon: Icons.cloud_upload_outlined,
                        text: AppStrings.pendingSyncBadge,
                        backgroundColor: TravelColors.secondarySurface,
                        textColor: TravelColors.secondaryText,
                      ),
                    if (expense.planEventTitle != null &&
                        expense.planEventTitle!.isNotEmpty)
                      _StatusBadge(
                        icon: Icons.event_outlined,
                        text: expense.planEventTitle!,
                        backgroundColor: TravelColors.secondarySurface,
                        textColor: TravelColors.text,
                      ),
                    if (expense.hasReceipt)
                      const _StatusBadge(
                        icon: Icons.receipt_outlined,
                        text: AppStrings.receiptChip,
                        backgroundColor: TravelColors.successBackground,
                        textColor: TravelColors.success,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    this.icon,
    required this.text,
    required this.backgroundColor,
    required this.textColor,
    this.borderColor,
  });

  final IconData? icon;
  final String text;
  final Color backgroundColor;
  final Color textColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(TravelRadii.badge),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: textColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
