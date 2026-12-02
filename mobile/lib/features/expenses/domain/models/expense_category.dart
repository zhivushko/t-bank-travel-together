import '../../../../l10n/app_strings.dart';

enum ExpenseCategory {
  food('FOOD', AppStrings.categoryFood),
  housing('HOUSING', AppStrings.categoryHousing),
  transport('TRANSPORT', AppStrings.categoryTransport),
  services('SERVICES', AppStrings.categoryServices),
  tickets('TICKETS', AppStrings.categoryTickets),
  entertainment('ENTERTAINMENT', AppStrings.categoryEntertainment),
  other('OTHER', AppStrings.categoryOther);

  const ExpenseCategory(this.apiValue, this.label);

  final String apiValue;
  final String label;

  String get serverApiValue {
    switch (this) {
      case ExpenseCategory.tickets:
      case ExpenseCategory.entertainment:
        return 'SERVICES';
      case ExpenseCategory.food:
      case ExpenseCategory.housing:
      case ExpenseCategory.transport:
      case ExpenseCategory.services:
      case ExpenseCategory.other:
        return apiValue;
    }
  }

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
