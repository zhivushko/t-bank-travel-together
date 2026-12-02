import 'package:flutter/material.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../theme/travel_theme.dart';
import '../../domain/models/expense_category.dart';

class ExpenseUiHelpers {
  ExpenseUiHelpers._();

  static const List<String> _monthsGenitive = [
    'янв',
    'фев',
    'мар',
    'апр',
    'мая',
    'июн',
    'июл',
    'авг',
    'сен',
    'окт',
    'ноя',
    'дек',
  ];

  static String formatShortDate(DateTime date) {
    final local = date.toLocal();
    final month = _monthsGenitive[local.month - 1];
    final nowYear = DateTime.now().year;
    if (local.year != nowYear) {
      return '${local.day} $month ${local.year}';
    }
    return '${local.day} $month';
  }

  static String formatDateTime(DateTime date) {
    final local = date.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '${formatShortDate(local)}, $hh:$mm';
  }

  static IconData categoryIcon(ExpenseCategory category) {
    switch (category) {
      case ExpenseCategory.food:
        return Icons.restaurant_rounded;
      case ExpenseCategory.housing:
        return Icons.hotel_rounded;
      case ExpenseCategory.transport:
        return Icons.directions_car_rounded;
      case ExpenseCategory.services:
        return Icons.miscellaneous_services_rounded;
      case ExpenseCategory.tickets:
        return Icons.confirmation_number_rounded;
      case ExpenseCategory.entertainment:
        return Icons.attractions_rounded;
      case ExpenseCategory.other:
        return Icons.receipt_long_rounded;
    }
  }

  static Color categoryBgColor(ExpenseCategory category) {
    switch (category) {
      case ExpenseCategory.food:
        return TravelColors.categoryFoodBackground;
      case ExpenseCategory.housing:
        return TravelColors.categoryHousingBackground;
      case ExpenseCategory.transport:
        return TravelColors.categoryTransportBackground;
      case ExpenseCategory.services:
      case ExpenseCategory.tickets:
        return TravelColors.categoryTicketsBackground;
      case ExpenseCategory.entertainment:
        return TravelColors.categoryEntertainmentBackground;
      case ExpenseCategory.other:
        return TravelColors.secondarySurface;
    }
  }

  static Color categoryIconColor(ExpenseCategory category) {
    switch (category) {
      case ExpenseCategory.food:
        return TravelColors.categoryFoodIcon;
      case ExpenseCategory.housing:
        return TravelColors.categoryHousingIcon;
      case ExpenseCategory.transport:
        return TravelColors.categoryTransportIcon;
      case ExpenseCategory.services:
      case ExpenseCategory.tickets:
        return TravelColors.categoryTicketsIcon;
      case ExpenseCategory.entertainment:
        return TravelColors.categoryEntertainmentIcon;
      case ExpenseCategory.other:
        return TravelColors.secondaryText;
    }
  }

  static String pluralizeExpenses(int count) =>
      AppStrings.pluralizeExpenses(count);
}
