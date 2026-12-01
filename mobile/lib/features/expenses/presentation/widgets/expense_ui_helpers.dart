import 'package:flutter/material.dart';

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
        return const Color(0xFFFFF2DF);
      case ExpenseCategory.housing:
        return const Color(0xFFEAF2FF);
      case ExpenseCategory.transport:
        return const Color(0xFFE9F7EF);
      case ExpenseCategory.tickets:
        return const Color(0xFFF3EBFF);
      case ExpenseCategory.entertainment:
        return const Color(0xFFFFEBF2);
      case ExpenseCategory.other:
        return const Color(0xFFF0F2F5);
    }
  }

  static Color categoryIconColor(ExpenseCategory category) {
    switch (category) {
      case ExpenseCategory.food:
        return const Color(0xFFC76B00);
      case ExpenseCategory.housing:
        return const Color(0xFF1F6FEB);
      case ExpenseCategory.transport:
        return const Color(0xFF1A7F4B);
      case ExpenseCategory.tickets:
        return const Color(0xFF7A3E9D);
      case ExpenseCategory.entertainment:
        return const Color(0xFFC2185B);
      case ExpenseCategory.other:
        return const Color(0xFF5A6270);
    }
  }

  static String pluralizeExpenses(int count) {
    final mod100 = count % 100;
    final mod10 = count % 10;
    if (mod100 >= 11 && mod100 <= 14) {
      return '$count трат';
    }
    if (mod10 == 1) {
      return '$count трата';
    }
    if (mod10 >= 2 && mod10 <= 4) {
      return '$count траты';
    }
    return '$count трат';
  }
}
