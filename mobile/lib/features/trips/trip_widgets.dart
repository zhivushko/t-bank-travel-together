import 'package:flutter/material.dart';

import '../../l10n/app_strings.dart';
import '../../theme/travel_theme.dart';
import 'trips_repository.dart';

class BalanceBadge extends StatelessWidget {
  const BalanceBadge(this.balance, {super.key});

  final int balance;

  @override
  Widget build(BuildContext context) {
    final label = switch (balance) {
      > 0 => AppStrings.owedToYou(money(balance)),
      < 0 => AppStrings.youOwe(money(balance.abs())),
      _ => AppStrings.zeroBalance,
    };
    final (background, foreground) = switch (balance) {
      > 0 => (TravelColors.successBackground, TravelColors.success),
      < 0 => (TravelColors.warningBackground, TravelColors.warning),
      _ => (TravelColors.secondarySurface, TravelColors.secondaryText),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(TravelRadii.badge),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          label,
          style: TextStyle(color: foreground, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class LoadError extends StatelessWidget {
  const LoadError(this.error, this.retry, {super.key});

  final Object? error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$error', textAlign: TextAlign.center),
          TextButton(onPressed: retry, child: const Text(AppStrings.retry)),
        ],
      ),
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(AppStrings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
