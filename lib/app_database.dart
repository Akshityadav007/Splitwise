import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

class AppDatabase {
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null) {
      return existing;
    }

    final dbPath = await getDatabasesPath();
    final database = await openDatabase(
      p.join(dbPath, 'splitwise_clone.db'),
      version: 2,
      onCreate: _createSchema,
      onUpgrade: _upgradeSchema,
    );
    _database = database;
    await _seedIfNeeded(database);
    await optimizeCategories();
    return database;
  }

  Future<AppSnapshot> loadSnapshot() async {
    final db = await database;
    final peopleRows = await db.query('people', orderBy: 'name');
    final groupRows = await db.query('groups', orderBy: 'name');
    final memberRows = await db.query('group_members');
    final expenseRows = await db.query('expenses', orderBy: 'date_millis DESC');
    final splitRows = await db.query('expense_splits');

    final membersByGroup = <String, List<String>>{};
    for (final row in memberRows) {
      final groupId = row['group_id'] as String;
      membersByGroup
          .putIfAbsent(groupId, () => [])
          .add(row['person_id'] as String);
    }

    final splitsByExpense = <String, List<String>>{};
    for (final row in splitRows) {
      final expenseId = row['expense_id'] as String;
      splitsByExpense
          .putIfAbsent(expenseId, () => [])
          .add(row['person_id'] as String);
    }

    return AppSnapshot(
      people: peopleRows
          .map(
            (row) => Person(
              id: row['id'] as String,
              name: row['name'] as String,
              initials: row['initials'] as String,
              colorValue: row['color_value'] as int,
            ),
          )
          .toList(),
      groups: groupRows
          .map(
            (row) => ExpenseGroup(
              id: row['id'] as String,
              name: row['name'] as String,
              subtitle: row['subtitle'] as String,
              iconCodePoint: row['icon_code_point'] as int,
              memberIds: membersByGroup[row['id']] ?? const [],
              colorValue: row['color_value'] as int,
            ),
          )
          .toList(),
      expenses: expenseRows
          .map(
            (row) => Expense(
              id: row['id'] as String,
              groupId: row['group_id'] as String,
              title: row['title'] as String,
              amount: (row['amount'] as num).toDouble(),
              paidById: row['paid_by_id'] as String,
              splitWithIds: splitsByExpense[row['id']] ?? const [],
              date: DateTime.fromMillisecondsSinceEpoch(
                row['date_millis'] as int,
              ),
              category: row['category'] as String? ?? 'Misc',
              categoryStatus: row['category_status'] as String? ?? 'pending',
              categoryIconCodePoint: row['category_icon_code_point'] as int,
            ),
          )
          .toList(),
    );
  }

  Future<void> addPerson(String name) async {
    final db = await database;
    final cleanName = name.trim();
    final id = _idFromName(cleanName);
    final initials = _initials(cleanName);
    await db.insert('people', {
      'id': id,
      'name': cleanName,
      'initials': initials,
      'color_value': _colorFor(id).toARGB32(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> addGroup({
    required String name,
    required List<String> memberIds,
  }) async {
    final db = await database;
    final cleanName = name.trim();
    final id =
        '${_idFromName(cleanName)}_${DateTime.now().microsecondsSinceEpoch}';
    final members = {'me', ...memberIds};
    await db.transaction((txn) async {
      await txn.insert('groups', {
        'id': id,
        'name': cleanName,
        'subtitle': '${members.length} members',
        'icon_code_point': Icons.groups_rounded.codePoint,
        'color_value': _colorFor(id).toARGB32(),
      });
      for (final memberId in members) {
        await txn.insert('group_members', {
          'group_id': id,
          'person_id': memberId,
        });
      }
    });
  }

  Future<void> addExpense(
    AddExpenseDraft draft,
    List<String> splitWithIds,
  ) async {
    final db = await database;
    final expenseId = draft.id ?? 'expense_${DateTime.now().microsecondsSinceEpoch}';
    final category = categorizeExpense(draft.title);
    final share = draft.amount / splitWithIds.length;
    await db.transaction((txn) async {
      await txn.insert('expenses', {
        'id': expenseId,
        'group_id': draft.groupId,
        'title': draft.title,
        'amount': draft.amount,
        'paid_by_id': draft.paidById,
        'date_millis': (draft.date ?? DateTime.now()).millisecondsSinceEpoch,
        'category': category.name,
        'category_status': category.status,
        'category_icon_code_point': category.icon.codePoint,
      });
      for (final personId in splitWithIds) {
        await txn.insert('expense_splits', {
          'expense_id': expenseId,
          'person_id': personId,
          'share_amount': share,
        });
      }
    });
  }

  Future<void> updateExpense(
    AddExpenseDraft draft,
    List<String> splitWithIds,
  ) async {
    final id = draft.id;
    if (id == null) {
      return;
    }
    final db = await database;
    final category = categorizeExpense(draft.title);
    final share = draft.amount / splitWithIds.length;
    await db.transaction((txn) async {
      await txn.update(
        'expenses',
        {
          'group_id': draft.groupId,
          'title': draft.title,
          'amount': draft.amount,
          'paid_by_id': draft.paidById,
          'date_millis': (draft.date ?? DateTime.now()).millisecondsSinceEpoch,
          'category': category.name,
          'category_status': category.status,
          'category_icon_code_point': category.icon.codePoint,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.delete('expense_splits', where: 'expense_id = ?', whereArgs: [id]);
      for (final personId in splitWithIds) {
        await txn.insert('expense_splits', {
          'expense_id': id,
          'person_id': personId,
          'share_amount': share,
        });
      }
    });
  }

  Future<void> deleteExpense(String id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('expense_splits', where: 'expense_id = ?', whereArgs: [id]);
      await txn.delete('expenses', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> deleteGroup(String id) async {
    final db = await database;
    await db.transaction((txn) async {
      final expenses = await txn.query('expenses', columns: ['id'], where: 'group_id = ?', whereArgs: [id]);
      for (final expense in expenses) {
        await txn.delete('expense_splits', where: 'expense_id = ?', whereArgs: [expense['id']]);
      }
      await txn.delete('expenses', where: 'group_id = ?', whereArgs: [id]);
      await txn.delete('group_members', where: 'group_id = ?', whereArgs: [id]);
      await txn.delete('groups', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<bool> deletePerson(String id) async {
    if (id == 'me') {
      return false;
    }
    final db = await database;
    final paidCount = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM expenses WHERE paid_by_id = ?', [id]),
    );
    final splitCount = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM expense_splits WHERE person_id = ?', [id]),
    );
    if ((paidCount ?? 0) > 0 || (splitCount ?? 0) > 0) {
      return false;
    }
    await db.transaction((txn) async {
      await txn.delete('group_members', where: 'person_id = ?', whereArgs: [id]);
      await txn.delete('people', where: 'id = ?', whereArgs: [id]);
    });
    return true;
  }

  Future<void> optimizeCategories() async {
    final db = await database;
    final rows = await db.query(
      'expenses',
      columns: ['id', 'title'],
      where: 'category_status = ? OR category IS NULL',
      whereArgs: ['pending'],
    );
    for (final row in rows) {
      final category = categorizeExpense(row['title'] as String);
      await db.update(
        'expenses',
        {
          'category': category.name,
          'category_status': category.status,
          'category_icon_code_point': category.icon.codePoint,
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE people (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        initials TEXT NOT NULL,
        color_value INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE groups (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        subtitle TEXT NOT NULL,
        icon_code_point INTEGER NOT NULL,
        color_value INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE group_members (
        group_id TEXT NOT NULL,
        person_id TEXT NOT NULL,
        PRIMARY KEY (group_id, person_id),
        FOREIGN KEY (group_id) REFERENCES groups(id),
        FOREIGN KEY (person_id) REFERENCES people(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE expenses (
        id TEXT PRIMARY KEY,
        group_id TEXT NOT NULL,
        title TEXT NOT NULL,
        amount REAL NOT NULL,
        paid_by_id TEXT NOT NULL,
        date_millis INTEGER NOT NULL,
        category TEXT NOT NULL DEFAULT 'Misc',
        category_status TEXT NOT NULL DEFAULT 'pending',
        category_icon_code_point INTEGER NOT NULL,
        FOREIGN KEY (group_id) REFERENCES groups(id),
        FOREIGN KEY (paid_by_id) REFERENCES people(id)
      )
    ''');
    await db.execute('''
      CREATE TABLE expense_splits (
        expense_id TEXT NOT NULL,
        person_id TEXT NOT NULL,
        share_amount REAL NOT NULL,
        PRIMARY KEY (expense_id, person_id),
        FOREIGN KEY (expense_id) REFERENCES expenses(id),
        FOREIGN KEY (person_id) REFERENCES people(id)
      )
    ''');
  }

  Future<void> _upgradeSchema(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute("ALTER TABLE expenses ADD COLUMN category TEXT NOT NULL DEFAULT 'Misc'");
      await db.execute("ALTER TABLE expenses ADD COLUMN category_status TEXT NOT NULL DEFAULT 'pending'");
    }
  }

  Future<void> _seedIfNeeded(Database db) async {
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM people'),
    );
    if (count != 0) {
      return;
    }

    final people = [
      const Person(
        id: 'me',
        name: 'You',
        initials: 'YO',
        colorValue: 0xFF1CC29F,
      ),
      const Person(
        id: 'maya',
        name: 'Maya',
        initials: 'MA',
        colorValue: 0xFF5977E3,
      ),
      const Person(
        id: 'arjun',
        name: 'Arjun',
        initials: 'AR',
        colorValue: 0xFFEA9D2F,
      ),
      const Person(
        id: 'neha',
        name: 'Neha',
        initials: 'NE',
        colorValue: 0xFFE45C89,
      ),
      const Person(
        id: 'kabir',
        name: 'Kabir',
        initials: 'KA',
        colorValue: 0xFF6C63FF,
      ),
    ];

    final groups = [
      const ExpenseGroup(
        id: 'goa',
        name: 'Goa trip',
        subtitle: 'Maya, Arjun, Neha',
        iconCodePoint: 0xe0d6,
        memberIds: ['me', 'maya', 'arjun', 'neha'],
        colorValue: 0xFF2AB7A9,
      ),
      const ExpenseGroup(
        id: 'home',
        name: 'Apartment',
        subtitle: 'Rent, groceries, utilities',
        iconCodePoint: 0xe318,
        memberIds: ['me', 'kabir', 'maya'],
        colorValue: 0xFF5667E8,
      ),
      const ExpenseGroup(
        id: 'team',
        name: 'Office lunches',
        subtitle: 'Team food orders',
        iconCodePoint: 0xe56c,
        memberIds: ['me', 'arjun', 'kabir', 'neha'],
        colorValue: 0xFFEF8E3D,
      ),
    ];

    final expenses = [
      Expense(
        id: 'e1',
        groupId: 'goa',
        title: 'Beach shack dinner',
        amount: 4600,
        paidById: 'me',
        splitWithIds: const ['me', 'maya', 'arjun', 'neha'],
        date: DateTime(2026, 5, 29),
        category: 'Food',
        categoryStatus: 'local',
        categoryIconCodePoint: Icons.dinner_dining.codePoint,
      ),
      Expense(
        id: 'e2',
        groupId: 'goa',
        title: 'Scooter rentals',
        amount: 2400,
        paidById: 'maya',
        splitWithIds: const ['me', 'maya', 'arjun', 'neha'],
        date: DateTime(2026, 5, 28),
        category: 'Travel',
        categoryStatus: 'local',
        categoryIconCodePoint: Icons.two_wheeler.codePoint,
      ),
      Expense(
        id: 'e3',
        groupId: 'home',
        title: 'June groceries',
        amount: 3550,
        paidById: 'kabir',
        splitWithIds: const ['me', 'kabir', 'maya'],
        date: DateTime(2026, 6, 1),
        category: 'Groceries',
        categoryStatus: 'local',
        categoryIconCodePoint: Icons.local_grocery_store.codePoint,
      ),
      Expense(
        id: 'e4',
        groupId: 'home',
        title: 'Internet bill',
        amount: 1499,
        paidById: 'me',
        splitWithIds: const ['me', 'kabir', 'maya'],
        date: DateTime(2026, 5, 25),
        category: 'Utilities',
        categoryStatus: 'local',
        categoryIconCodePoint: Icons.wifi.codePoint,
      ),
      Expense(
        id: 'e5',
        groupId: 'team',
        title: 'Friday biryani',
        amount: 2200,
        paidById: 'arjun',
        splitWithIds: const ['me', 'arjun', 'kabir', 'neha'],
        date: DateTime(2026, 5, 31),
        category: 'Food',
        categoryStatus: 'local',
        categoryIconCodePoint: Icons.lunch_dining.codePoint,
      ),
    ];

    await db.transaction((txn) async {
      for (final person in people) {
        await txn.insert('people', {
          'id': person.id,
          'name': person.name,
          'initials': person.initials,
          'color_value': person.colorValue,
        });
      }
      for (final group in groups) {
        await txn.insert('groups', {
          'id': group.id,
          'name': group.name,
          'subtitle': group.subtitle,
          'icon_code_point': group.iconCodePoint,
          'color_value': group.colorValue,
        });
        for (final personId in group.memberIds) {
          await txn.insert('group_members', {
            'group_id': group.id,
            'person_id': personId,
          });
        }
      }
      for (final expense in expenses) {
        await txn.insert('expenses', {
          'id': expense.id,
          'group_id': expense.groupId,
          'title': expense.title,
          'amount': expense.amount,
          'paid_by_id': expense.paidById,
          'date_millis': expense.date.millisecondsSinceEpoch,
          'category': expense.category,
          'category_status': expense.categoryStatus,
          'category_icon_code_point': expense.categoryIconCodePoint,
        });
        final share = expense.amount / expense.splitWithIds.length;
        for (final personId in expense.splitWithIds) {
          await txn.insert('expense_splits', {
            'expense_id': expense.id,
            'person_id': personId,
            'share_amount': share,
          });
        }
      }
    });
  }

  String _idFromName(String value) {
    final id = value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return id.replaceAll(RegExp(r'^_+|_+$'), '').ifEmpty('item');
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty);
    return parts
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join()
        .padRight(2, 'X');
  }

  Color _colorFor(String seed) {
    final colors = [0xFF1CC29F, 0xFF5977E3, 0xFFEA9D2F, 0xFFE45C89, 0xFF6C63FF];
    final index =
        seed.codeUnits.fold(0, (sum, code) => sum + code) % colors.length;
    return Color(colors[index]);
  }
}

ExpenseCategory categorizeExpense(String title) {
  final text = title.toLowerCase();
  const rules = <ExpenseCategory>[
    ExpenseCategory('Food', 'local', Icons.restaurant, ['food', 'dinner', 'lunch', 'breakfast', 'biryani', 'pizza', 'cafe', 'coffee', 'swiggy', 'zomato']),
    ExpenseCategory('Groceries', 'local', Icons.local_grocery_store, ['grocery', 'groceries', 'vegetable', 'fruit', 'milk', 'bread', 'mart', 'supermarket']),
    ExpenseCategory('Travel', 'local', Icons.directions_car, ['uber', 'ola', 'taxi', 'metro', 'train', 'flight', 'scooter', 'fuel', 'petrol', 'rentals']),
    ExpenseCategory('Utilities', 'local', Icons.bolt, ['electricity', 'internet', 'wifi', 'water', 'gas', 'bill', 'recharge']),
    ExpenseCategory('Rent', 'local', Icons.home_work, ['rent', 'deposit', 'maintenance']),
    ExpenseCategory('Shopping', 'local', Icons.shopping_bag, ['amazon', 'flipkart', 'shopping', 'clothes', 'shoes']),
    ExpenseCategory('Health', 'local', Icons.local_hospital, ['doctor', 'medicine', 'pharmacy', 'hospital', 'clinic']),
    ExpenseCategory('Entertainment', 'local', Icons.movie, ['movie', 'netflix', 'prime', 'game', 'ticket', 'concert']),
  ];
  for (final rule in rules) {
    if (rule.keywords.any(text.contains)) {
      return rule;
    }
  }
  return const ExpenseCategory('Misc', 'pending', Icons.category, []);
}

class ExpenseCategory {
  const ExpenseCategory(this.name, this.status, this.icon, this.keywords);

  final String name;
  final String status;
  final IconData icon;
  final List<String> keywords;
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
