import 'package:flutter/material.dart';

import '../../domain/models/dispute.dart';
import '../../domain/models/expense.dart';
import '../../domain/utils/split_calculator.dart';
import '../../domain/utils/temp_id_generator.dart';
import '../theme/expense_theme.dart';

class CreateDisputeScreen extends StatefulWidget {
  const CreateDisputeScreen({
    super.key,
    required this.expense,
    required this.currentUserId,
    required this.currentUserName,
  });

  final Expense expense;
  final String currentUserId;
  final String currentUserName;

  @override
  State<CreateDisputeScreen> createState() => _CreateDisputeScreenState();
}

class _CreateDisputeScreenState extends State<CreateDisputeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _submitting = true);

    final dispute = Dispute(
      clientTempId: TempIdGenerator.generate(prefix: 'disp'),
      expenseId: widget.expense.id,
      expenseClientTempId: widget.expense.clientTempId,
      openedByUserId: widget.currentUserId,
      openedByName: widget.currentUserName,
      reason: _reasonController.text.trim(),
      status: DisputeStatus.open,
      createdAt: DateTime.now(),
      isSynced: false,
    );
    Navigator.of(context).pop(dispute);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ExpenseColors.background,
      appBar: AppBar(
        backgroundColor: ExpenseColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: ExpenseColors.textPrimary,
        title: const Text(
          'Оспорить расход',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: ExpenseColors.textPrimary,
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ExpenseColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: ExpenseColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Расход',
                    style: TextStyle(
                      fontSize: 12,
                      color: ExpenseColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.expense.title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: ExpenseColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        SplitCalculator.formatKopecks(
                          widget.expense.amountKopecks,
                        ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: ExpenseColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: ExpenseColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: ExpenseColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Причина спора',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: ExpenseColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _reasonController,
                    maxLines: 4,
                    minLines: 3,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      hintText:
                          'Например: сумма в чеке меньше или я не участвовал в этой трате',
                      hintStyle: const TextStyle(
                        color: ExpenseColors.textSecondary,
                        fontSize: 14,
                      ),
                      filled: true,
                      fillColor: ExpenseColors.surfaceSecondary,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Опишите причину спора';
                      }
                      if (value.trim().length < 3) {
                        return 'Укажите более подробную причину';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: ExpenseColors.primaryYellow,
                foregroundColor: ExpenseColors.textPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'Открыть спор',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
