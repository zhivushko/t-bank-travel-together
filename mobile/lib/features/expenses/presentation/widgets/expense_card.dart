import 'package:flutter/material.dart';

import '../../domain/models/expense.dart';
import '../../domain/utils/split_calculator.dart';
import '../theme/expense_theme.dart';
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
      color: ExpenseColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDisputed
                  ? ExpenseColors.disputeBorder.withValues(alpha: 0.7)
                  : ExpenseColors.border,
            ),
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
                      borderRadius: BorderRadius.circular(12),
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
                                  color: ExpenseColors.textPrimary,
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
                                color: ExpenseColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${expense.category.label} • $dateText • ${expense.payerName}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: ExpenseColors.textSecondary,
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
                        text: '⚠️ Спорный расход',
                        backgroundColor: ExpenseColors.disputeBg,
                        borderColor: ExpenseColors.disputeBorder,
                        textColor: ExpenseColors.disputeText,
                      ),
                    if (!expense.isSynced)
                      const _StatusBadge(
                        icon: Icons.cloud_upload_outlined,
                        text: 'Ожидает отправки',
                        backgroundColor: ExpenseColors.surfaceSecondary,
                        textColor: ExpenseColors.textSecondary,
                      ),
                    if (expense.planEventTitle != null &&
                        expense.planEventTitle!.isNotEmpty)
                      _StatusBadge(
                        icon: Icons.event_outlined,
                        text: expense.planEventTitle!,
                        backgroundColor: ExpenseColors.surfaceSecondary,
                        textColor: ExpenseColors.textPrimary,
                      ),
                    if (expense.hasReceipt)
                      const _StatusBadge(
                        icon: Icons.receipt_outlined,
                        text: 'Чек',
                        backgroundColor: ExpenseColors.successBg,
                        textColor: ExpenseColors.successText,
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
        borderRadius: BorderRadius.circular(10),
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
