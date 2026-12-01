import 'package:flutter/material.dart';

import '../../data/balances_repository.dart';
import '../../domain/models/settlement_transfer.dart';
import '../../domain/models/suggested_transfer.dart';
import '../../domain/utils/balance_formatter.dart';
import '../theme/balance_theme.dart';

class TransferSimulationScreen extends StatefulWidget {
  const TransferSimulationScreen({
    super.key,
    required this.tripId,
    required this.currentUserId,
    required this.suggestion,
    required this.repository,
  });

  final String tripId;
  final String currentUserId;
  final SuggestedTransfer suggestion;
  final BalancesRepository repository;

  @override
  State<TransferSimulationScreen> createState() =>
      _TransferSimulationScreenState();
}

class _TransferSimulationScreenState extends State<TransferSimulationScreen> {
  static const List<String> _stickers = ['✈️', '🏖️', '🍕', '🚕', '🎉'];

  TransferBank _selectedBank = TransferBank.tbank;
  String _selectedSticker = '✈️';
  late final TextEditingController _commentController;

  @override
  void initState() {
    super.initState();
    _commentController = TextEditingController();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final created = await widget.repository.markAsTransferred(
      tripId: widget.tripId,
      fromUserId: widget.currentUserId,
      toUserId: widget.suggestion.toUserId,
      amountKopecks: widget.suggestion.amountKopecks,
      bank: _selectedBank,
      comment: _commentController.text,
      sticker: _selectedSticker,
    );

    if (!mounted) return;
    if (created != null) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.repository.errorMessage ?? 'Не удалось отметить перевод',
          ),
          backgroundColor: BalanceColors.dangerText,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BalanceColors.background,
      appBar: AppBar(
        backgroundColor: BalanceColors.surface,
        elevation: 0,
        title: const Text(
          'Перевод участнику',
          style: TextStyle(
            color: BalanceColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: const IconThemeData(color: BalanceColors.textPrimary),
      ),
      body: ListenableBuilder(
        listenable: widget.repository,
        builder: (context, _) {
          final isSubmitting = widget.repository.isSubmittingTransfer;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SummaryHeaderCard(suggestion: widget.suggestion),
                const SizedBox(height: 16),
                const Text(
                  'Банк для перевода',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: BalanceColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: TransferBank.values.map((bank) {
                    final selected = _selectedBank == bank;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: bank == TransferBank.values.last ? 0 : 8,
                        ),
                        child: _BankOptionCard(
                          bank: bank,
                          selected: selected,
                          onTap: isSubmitting
                              ? null
                              : () => setState(() => _selectedBank = bank),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Стикер к переводу',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: BalanceColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  children: _stickers.map((sticker) {
                    final selected = _selectedSticker == sticker;
                    return ChoiceChip(
                      label: Text(
                        sticker,
                        style: const TextStyle(fontSize: 20),
                      ),
                      selected: selected,
                      selectedColor: BalanceColors.primaryYellow,
                      backgroundColor: BalanceColors.surface,
                      side: BorderSide(
                        color: selected
                            ? BalanceColors.textPrimary
                            : BalanceColors.border,
                      ),
                      onSelected: isSubmitting
                          ? null
                          : (_) => setState(() => _selectedSticker = sticker),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Комментарий',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: BalanceColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _commentController,
                  enabled: !isSubmitting,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Например: за жильё и билеты',
                    filled: true,
                    fillColor: BalanceColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: BalanceColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: BalanceColors.border),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: isSubmitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: BalanceColors.primaryYellow,
                    foregroundColor: BalanceColors.textPrimary,
                    disabledBackgroundColor: BalanceColors.surfaceSecondary,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: BalanceColors.textPrimary,
                          ),
                        )
                      : Text(
                          'Отметить как переведено $_selectedSticker',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SummaryHeaderCard extends StatelessWidget {
  const _SummaryHeaderCard({required this.suggestion});

  final SuggestedTransfer suggestion;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: BalanceColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BalanceColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Получатель',
            style: TextStyle(
              fontSize: 13,
              color: BalanceColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            suggestion.toUserName,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: BalanceColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Сумма перевода',
            style: TextStyle(
              fontSize: 13,
              color: BalanceColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formatKopecks(suggestion.amountKopecks),
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: BalanceColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _BankOptionCard extends StatelessWidget {
  const _BankOptionCard({
    required this.bank,
    required this.selected,
    required this.onTap,
  });

  final TransferBank bank;
  final bool selected;
  final VoidCallback? onTap;

  Color get _accentColor {
    switch (bank) {
      case TransferBank.tbank:
        return BalanceColors.tbankAccent;
      case TransferBank.sber:
        return BalanceColors.sberAccent;
      case TransferBank.gpb:
        return BalanceColors.gpbAccent;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? BalanceColors.surface : BalanceColors.surfaceSecondary,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? BalanceColors.textPrimary : BalanceColors.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: _accentColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  bank.apiValue[0],
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: bank == TransferBank.tbank
                        ? BalanceColors.textPrimary
                        : Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                bank.label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: BalanceColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
