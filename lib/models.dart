import 'package:flutter/material.dart';

class Person {
  const Person({
    required this.id,
    required this.name,
    required this.initials,
    required this.colorValue,
  });

  final String id;
  final String name;
  final String initials;
  final int colorValue;

  Color get color => Color(colorValue);
}

class ExpenseGroup {
  const ExpenseGroup({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.iconCodePoint,
    required this.memberIds,
    required this.colorValue,
  });

  final String id;
  final String name;
  final String subtitle;
  final int iconCodePoint;
  final List<String> memberIds;
  final int colorValue;

  Color get color => Color(colorValue);

  IconData get icon => IconData(iconCodePoint, fontFamily: 'MaterialIcons');
}

class Expense {
  const Expense({
    required this.id,
    required this.groupId,
    required this.title,
    required this.amount,
    required this.paidById,
    required this.splitWithIds,
    required this.date,
    required this.category,
    required this.categoryStatus,
    required this.categoryIconCodePoint,
  });

  final String id;
  final String groupId;
  final String title;
  final double amount;
  final String paidById;
  final List<String> splitWithIds;
  final DateTime date;
  final String category;
  final String categoryStatus;
  final int categoryIconCodePoint;

  IconData get categoryIcon {
    return IconData(categoryIconCodePoint, fontFamily: 'MaterialIcons');
  }
}

class AppSnapshot {
  const AppSnapshot({
    required this.people,
    required this.groups,
    required this.expenses,
  });

  final List<Person> people;
  final List<ExpenseGroup> groups;
  final List<Expense> expenses;
}

class AddExpenseDraft {
  const AddExpenseDraft({
    this.id,
    required this.groupId,
    required this.paidById,
    required this.title,
    required this.amount,
    this.date,
  });

  final String? id;
  final String groupId;
  final String paidById;
  final String title;
  final double amount;
  final DateTime? date;
}
