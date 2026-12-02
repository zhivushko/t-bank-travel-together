import 'package:flutter/material.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../theme/travel_theme.dart';
import '../../domain/models/dispute.dart';
import '../../domain/models/expense.dart';
import '../../domain/utils/split_calculator.dart';
import '../../domain/utils/temp_id_generator.dart';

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
      backgroundColor: TravelColors.background,
      appBar: AppBar(
        title: const Text(AppStrings.disputeExpenseAction),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: TravelDecorations.card(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    AppStrings.expenseLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: TravelColors.secondaryText,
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
                            color: TravelColors.text,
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
                          color: TravelColors.text,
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
              decoration: TravelDecorations.card(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    AppStrings.disputeReasonTitle,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: TravelColors.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _reasonController,
                    maxLines: 4,
                    minLines: 3,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: AppStrings.disputeReasonHint,
                      hintStyle: TextStyle(
                        color: TravelColors.secondaryText,
                        fontSize: 14,
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return AppStrings.disputeReasonEmpty;
                      }
                      if (value.trim().length < 3) {
                        return AppStrings.disputeReasonTooShort;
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
          child: FilledButton(
            onPressed: _submitting ? null : _submit,
            child: const Text(AppStrings.openDisputeAction),
          ),
        ),
      ),
    );
  }
}
