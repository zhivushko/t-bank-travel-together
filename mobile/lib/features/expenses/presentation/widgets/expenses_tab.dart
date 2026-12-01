import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../theme/travel_theme.dart';
import '../../data/expenses_repository.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/expense_category.dart';
import '../../domain/utils/split_calculator.dart';
import 'expense_card.dart';

class ExpensesTab extends StatefulWidget {
  const ExpensesTab({
    super.key,
    required this.tripId,
    required this.repository,
    this.onExpenseTap,
    this.onAddExpenseTap,
  });

  final String tripId;
  final ExpensesRepository repository;
  final ValueChanged<Expense>? onExpenseTap;
  final VoidCallback? onAddExpenseTap;

  @override
  State<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends State<ExpensesTab> {
  List<Expense> _expenses = [];
  ExpenseCategory? _selectedCategory;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_onRepositoryChanged);
    _expenses = widget.repository.getCachedExpenses(widget.tripId);
    if (_expenses.isNotEmpty) {
      _isLoading = false;
    }
    unawaited(_loadExpenses());
  }

  @override
  void didUpdateWidget(covariant ExpensesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      oldWidget.repository.removeListener(_onRepositoryChanged);
      widget.repository.addListener(_onRepositoryChanged);
    }
    if (oldWidget.tripId != widget.tripId ||
        oldWidget.repository != widget.repository) {
      _expenses = widget.repository.getCachedExpenses(widget.tripId);
      unawaited(_loadExpenses());
    }
  }

  @override
  void dispose() {
    widget.repository.removeListener(_onRepositoryChanged);
    super.dispose();
  }

  void _onRepositoryChanged() {
    if (!mounted) return;
    setState(() {
      _expenses = widget.repository.getCachedExpenses(widget.tripId);
    });
  }

  Future<void> _loadExpenses() async {
    try {
      final loaded = await widget.repository.getExpenses(widget.tripId);
      if (!mounted) return;
      setState(() {
        _expenses = loaded;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  List<Expense> get _filteredExpenses {
    final sorted = List<Expense>.from(_expenses)
      ..sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
    if (_selectedCategory == null) return sorted;
    return sorted
        .where((expense) => expense.category == _selectedCategory)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final visibleExpenses = _filteredExpenses;
    final totalKopecks = _expenses.fold<int>(
      0,
      (sum, item) => sum + item.amountKopecks,
    );
    final disputedCount = _expenses.where((e) => e.hasActiveDispute).length;

    return ColoredBox(
      color: TravelColors.background,
      child: Stack(
        children: [
          RefreshIndicator(
            color: TravelColors.text,
            backgroundColor: TravelColors.yellow,
            onRefresh: _loadExpenses,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      _SummaryCard(
                        totalKopecks: totalKopecks,
                        count: _expenses.length,
                        disputedCount: disputedCount,
                      ),
                      if (!widget.repository.isOnline ||
                          widget.repository.pendingCount > 0 ||
                          widget.repository.isSyncing) ...[
                        const SizedBox(height: 12),
                        _OfflineBanner(
                          isOnline: widget.repository.isOnline,
                          isSyncing: widget.repository.isSyncing,
                          pendingCount: widget.repository.pendingCount,
                          onSyncTap: widget.repository.syncPendingOperations,
                        ),
                      ],
                      if (_errorMessage != null && _expenses.isEmpty) ...[
                        const SizedBox(height: 12),
                        _ErrorBanner(
                          message: _errorMessage!,
                          onRetry: _loadExpenses,
                        ),
                      ],
                      const SizedBox(height: 16),
                      _CategoryFilterRow(
                        selected: _selectedCategory,
                        onSelected: (category) {
                          setState(() {
                            _selectedCategory = category;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        AppStrings.groupExpensesTitle,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: TravelColors.text,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: TravelColors.yellow,
                            ),
                          ),
                        )
                      else if (visibleExpenses.isEmpty)
                        _EmptyExpensesView(
                          isFiltered: _selectedCategory != null,
                          onResetFilter: () {
                            setState(() {
                              _selectedCategory = null;
                            });
                          },
                          onAddTap: widget.onAddExpenseTap,
                        )
                      else
                        for (var i = 0; i < visibleExpenses.length; i++) ...[
                          ExpenseCard(
                            expense: visibleExpenses[i],
                            onTap: () =>
                                widget.onExpenseTap?.call(visibleExpenses[i]),
                          ),
                          if (i < visibleExpenses.length - 1)
                            const SizedBox(height: 10),
                        ],
                    ]),
                  ),
                ),
              ],
            ),
          ),
          if (widget.onAddExpenseTap != null)
            Positioned(
              right: 16,
              bottom: 16,
              child: FloatingActionButton(
                onPressed: widget.onAddExpenseTap,
                backgroundColor: TravelColors.yellow,
                foregroundColor: TravelColors.text,
                elevation: 3,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(TravelRadii.card),
                ),
                child: const Icon(Icons.add_rounded, size: 28),
              ),
            ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.totalKopecks,
    required this.count,
    required this.disputedCount,
  });

  final int totalKopecks;
  final int count;
  final int disputedCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: TravelDecorations.card(),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  AppStrings.expensesTotalTitle,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: TravelColors.secondaryText,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  SplitCalculator.formatKopecks(totalKopecks),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: TravelColors.text,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppStrings.pluralizeExpenses(count),
                  style: const TextStyle(
                    fontSize: 13,
                    color: TravelColors.secondaryText,
                  ),
                ),
              ],
            ),
          ),
          if (disputedCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: TravelColors.warningBackground,
                borderRadius: BorderRadius.circular(TravelRadii.chip),
                border: Border.all(color: TravelColors.warningBorder),
              ),
              child: Text(
                AppStrings.disputedCountBadge(disputedCount),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: TravelColors.warning,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({
    required this.isOnline,
    required this.isSyncing,
    required this.pendingCount,
    required this.onSyncTap,
  });

  final bool isOnline;
  final bool isSyncing;
  final int pendingCount;
  final VoidCallback onSyncTap;

  @override
  Widget build(BuildContext context) {
    final String title;
    if (isSyncing) {
      title = AppStrings.offlineSyncing;
    } else if (!isOnline) {
      title = pendingCount > 0
          ? AppStrings.offlineQueueCount(pendingCount)
          : AppStrings.offlineModeHint;
    } else {
      title = AppStrings.pendingQueueCount(pendingCount);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: TravelColors.offlinePillBackground,
        borderRadius: BorderRadius.circular(TravelRadii.field),
      ),
      child: Row(
        children: [
          Icon(
            isOnline ? Icons.sync_rounded : Icons.wifi_off_rounded,
            color: TravelColors.yellow,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (isOnline && !isSyncing && pendingCount > 0)
            TextButton(
              onPressed: onSyncTap,
              style: TextButton.styleFrom(
                foregroundColor: TravelColors.yellow,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
              ),
              child: const Text(
                AppStrings.sendNow,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryFilterRow extends StatelessWidget {
  const _CategoryFilterRow({
    required this.selected,
    required this.onSelected,
  });

  final ExpenseCategory? selected;
  final ValueChanged<ExpenseCategory?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _FilterChip(
            label: AppStrings.filterAll,
            isSelected: selected == null,
            onTap: () => onSelected(null),
          ),
          const SizedBox(width: 8),
          for (final category in ExpenseCategory.values) ...[
            _FilterChip(
              label: category.label,
              isSelected: selected == category,
              onTap: () => onSelected(category),
            ),
            if (category != ExpenseCategory.values.last)
              const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? TravelColors.yellow : TravelColors.surface,
      borderRadius: BorderRadius.circular(TravelRadii.chip),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TravelRadii.chip),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(TravelRadii.chip),
            border: Border.all(
              color: isSelected ? TravelColors.yellow : TravelColors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: TravelColors.text,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyExpensesView extends StatelessWidget {
  const _EmptyExpensesView({
    required this.isFiltered,
    required this.onResetFilter,
    this.onAddTap,
  });

  final bool isFiltered;
  final VoidCallback onResetFilter;
  final VoidCallback? onAddTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: TravelDecorations.card(),
      child: Column(
        children: [
          const Icon(
            Icons.receipt_long_outlined,
            size: 44,
            color: TravelColors.secondaryText,
          ),
          const SizedBox(height: 12),
          Text(
            isFiltered
                ? AppStrings.emptyCategoryExpenses
                : AppStrings.emptyExpenses,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: TravelColors.text,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            isFiltered
                ? AppStrings.emptyCategoryHint
                : AppStrings.emptyExpensesHint,
            style: const TextStyle(
              fontSize: 13,
              color: TravelColors.secondaryText,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          if (isFiltered)
            OutlinedButton(
              onPressed: onResetFilter,
              child: const Text(AppStrings.showAllExpenses),
            )
          else if (onAddTap != null)
            ElevatedButton(
              onPressed: onAddTap,
              child: const Text(AppStrings.addExpense),
            ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: TravelColors.dangerBackground,
        borderRadius: BorderRadius.circular(TravelRadii.field),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: TravelColors.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: TravelColors.danger, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text(AppStrings.retry),
          ),
        ],
      ),
    );
  }
}
