/// Supported categories for a trip expense.
enum ExpenseCategory {
  food('FOOD', 'Еда'),
  housing('HOUSING', 'Жильё'),
  transport('TRANSPORT', 'Транспорт'),
  tickets('TICKETS', 'Билеты'),
  entertainment('ENTERTAINMENT', 'Развлечения'),
  other('OTHER', 'Другое');

  const ExpenseCategory(this.apiValue, this.label);

  /// Backend wire identifier.
  final String apiValue;

  /// Human-readable Russian label matching the design mockups.
  final String label;

  /// Parses an [ExpenseCategory] from a backend string, falling back to [other].
  static ExpenseCategory fromApi(String? value) {
    if (value == null) return ExpenseCategory.other;
    final normalized = value.trim().toUpperCase();
    for (final category in ExpenseCategory.values) {
      if (category.apiValue == normalized) {
        return category;
      }
    }
    return ExpenseCategory.other;
  }
}
