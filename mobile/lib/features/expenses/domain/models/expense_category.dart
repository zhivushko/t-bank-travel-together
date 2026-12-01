import '../../../../l10n/app_strings.dart';

enum ExpenseCategory {
  food('FOOD', AppStrings.categoryFood),
  housing('HOUSING', AppStrings.categoryHousing),
  transport('TRANSPORT', AppStrings.categoryTransport),
  tickets('TICKETS', AppStrings.categoryTickets),
  entertainment('ENTERTAINMENT', AppStrings.categoryEntertainment),
  other('OTHER', AppStrings.categoryOther);

  const ExpenseCategory(this.apiValue, this.label);

  final String apiValue;
  final String label;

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
