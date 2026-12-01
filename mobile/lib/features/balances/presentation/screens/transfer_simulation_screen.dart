import 'package:flutter/material.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../theme/travel_theme.dart';
import '../../data/balances_repository.dart';
import '../../domain/models/settlement_transfer.dart';
import '../../domain/models/suggested_transfer.dart';
import '../../domain/utils/balance_formatter.dart';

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
            widget.repository.errorMessage ?? AppStrings.transferMarkError,
          ),
          backgroundColor: TravelColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TravelColors.background,
      appBar: AppBar(
        backgroundColor: TravelColors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          AppStrings.transferScreenTitle,
          style: TextStyle(
            color: TravelColors.text,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: const IconThemeData(color: TravelColors.text),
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
                  AppStrings.bankForTransfer,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: TravelColors.text,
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
                  AppStrings.stickerForTransfer,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: TravelColors.text,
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
                      selectedColor: TravelColors.yellow,
                      backgroundColor: TravelColors.surface,
                      side: BorderSide(
                        color: selected
                            ? TravelColors.text
                            : TravelColors.border,
                      ),
                      onSelected: isSubmitting
                          ? null
                          : (_) => setState(() => _selectedSticker = sticker),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                const Text(
                  AppStrings.commentLabel,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: TravelColors.text,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _commentController,
                  enabled: !isSubmitting,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: AppStrings.transferCommentHint,
                    filled: true,
                    fillColor: TravelColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(TravelRadii.field),
                      borderSide: const BorderSide(color: TravelColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(TravelRadii.field),
                      borderSide: const BorderSide(color: TravelColors.border),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: isSubmitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: TravelColors.yellow,
                    foregroundColor: TravelColors.text,
                    disabledBackgroundColor: TravelColors.secondarySurface,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(TravelRadii.button),
                    ),
                    elevation: 0,
                  ),
                  child: isSubmitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: TravelColors.text,
                          ),
                        )
                      : Text(
                          AppStrings.markAsTransferred(_selectedSticker),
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
      decoration: TravelDecorations.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            AppStrings.transferRecipient,
            style: TextStyle(
              fontSize: 13,
              color: TravelColors.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            suggestion.toUserName,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: TravelColors.text,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            AppStrings.transferAmount,
            style: TextStyle(
              fontSize: 13,
              color: TravelColors.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formatKopecks(suggestion.amountKopecks),
            style: const TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: TravelColors.text,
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
        return TravelColors.yellow;
      case TransferBank.sber:
        return TravelColors.sberAccent;
      case TransferBank.gpb:
        return TravelColors.gpbAccent;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? TravelColors.surface : TravelColors.secondarySurface,
      borderRadius: BorderRadius.circular(TravelRadii.field),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TravelRadii.field),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(TravelRadii.field),
            border: Border.all(
              color: selected ? TravelColors.text : TravelColors.border,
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
                        ? TravelColors.text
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
                  color: TravelColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
