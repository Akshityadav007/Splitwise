import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_database.dart';
import 'models.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SplitwiseCloneApp());
}

const _mint = Color(0xFF18B99A);
const _ink = Color(0xFF172326);
const _muted = Color(0xFF6A777C);
const _canvas = Color(0xFFF3F7F5);
const _line = Color(0xFFE0E9E6);
const _owed = Color(0xFF10906F);
const _owe = Color(0xFFD94F45);
const _coral = Color(0xFFFF6F61);
const _blue = Color(0xFF4D73E6);

class SplitwiseCloneApp extends StatelessWidget {
  const SplitwiseCloneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Splitwise',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _mint,
          primary: _mint,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: _canvas,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: _ink,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: _ink,
            fontSize: 24,
            fontWeight: FontWeight.w900,
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: _line),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _mint, width: 2),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _mint,
            foregroundColor: Colors.white,
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _database = AppDatabase();
  int _tab = 0;
  AppSnapshot? _snapshot;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await Future<void>.delayed(const Duration(milliseconds: 450));
    final snapshot = await _database.loadSnapshot();
    if (!mounted) {
      return;
    }
    setState(() {
      _snapshot = snapshot;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    if (_loading || snapshot == null) {
      return const OptimizingSplash();
    }

    final pages = [
      GroupsPage(
        snapshot: snapshot,
        onGroupTap: _openGroup,
        onCreateGroup: _showCreateGroupSheet,
      ),
      FriendsPage(
        people: snapshot.people,
        balances: _friendBalances(snapshot),
        onAddFriend: _showAddFriendSheet,
        onDeleteFriend: _deleteFriend,
      ),
      AnalyticsPage(snapshot: snapshot),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titleForTab()),
        actions: [
          IconButton(
            tooltip: 'Add friend',
            onPressed: _showAddFriendSheet,
            icon: const Icon(Icons.person_add_alt_1),
          ),
        ],
      ),
      body: pages[_tab],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddExpenseSheet(snapshot),
        backgroundColor: _coral,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add expense'),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        indicatorColor: _mint.withValues(alpha: 0.14),
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Groups',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Friends',
          ),
          NavigationDestination(
            icon: Icon(Icons.insert_chart_outlined),
            selectedIcon: Icon(Icons.insert_chart),
            label: 'Analytics',
          ),
        ],
      ),
    );
  }

  String _titleForTab() {
    return switch (_tab) {
      0 => 'Groups',
      1 => 'Friends',
      _ => 'Analytics',
    };
  }

  void _openGroup(ExpenseGroup group) {
    final snapshot = _snapshot;
    if (snapshot == null) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => GroupDetailPage(
          group: group,
          people: snapshot.people,
          expenses: snapshot.expenses
              .where((expense) => expense.groupId == group.id)
              .toList(),
          balance: balanceForGroup(snapshot.expenses, group.id),
          onEditExpense: _showEditExpenseSheet,
          onDeleteExpense: _deleteExpense,
          onDeleteGroup: () => _deleteGroup(group),
          onSettle: () {
            Navigator.of(context).pop();
            _showSnack('Marked ${group.name} as settled');
          },
        ),
      ),
    );
  }

  void _showCreateGroupSheet() {
    final snapshot = _snapshot;
    if (snapshot == null) {
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => CreateGroupSheet(
        people: snapshot.people.where((person) => person.id != 'me').toList(),
        onCreate: (name, memberIds) async {
          await _database.addGroup(name: name, memberIds: memberIds);
          if (!mounted) {
            return;
          }
          Navigator.of(context).pop();
          await _load();
          _showSnack('Group created');
        },
      ),
    );
  }

  void _showAddFriendSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => AddFriendSheet(
        onAdd: (name) async {
          await _database.addPerson(name);
          if (!mounted) {
            return;
          }
          Navigator.of(context).pop();
          await _load();
          _showSnack('Friend added');
        },
      ),
    );
  }

  void _showAddExpenseSheet(AppSnapshot snapshot) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => AddExpenseSheet(
        groups: snapshot.groups,
        people: snapshot.people,
        onAdd: (draft) async {
          final group = snapshot.groups.firstWhere(
            (item) => item.id == draft.groupId,
          );
          await _database.addExpense(draft, group.memberIds);
          if (!mounted) {
            return;
          }
          Navigator.of(context).pop();
          await _load();
          _showSnack('Expense added');
        },
      ),
    );
  }

  void _showEditExpenseSheet(Expense expense) {
    final snapshot = _snapshot;
    if (snapshot == null) {
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => AddExpenseSheet(
        groups: snapshot.groups,
        people: snapshot.people,
        expense: expense,
        onAdd: (draft) async {
          final group = snapshot.groups.firstWhere(
            (item) => item.id == draft.groupId,
          );
          await _database.updateExpense(draft, group.memberIds);
          if (!mounted) {
            return;
          }
          Navigator.of(context).pop();
          Navigator.of(context).pop();
          await _load();
          _showSnack('Expense updated');
        },
      ),
    );
  }

  Future<void> _deleteExpense(Expense expense) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete expense?',
      message: '${expense.title} will be removed from balances and analytics.',
    );
    if (!confirmed) {
      return;
    }
    await _database.deleteExpense(expense.id);
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
    await _load();
    _showSnack('Expense deleted');
  }

  Future<void> _deleteGroup(ExpenseGroup group) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete group?',
      message: '${group.name} and its expenses will be removed.',
    );
    if (!confirmed) {
      return;
    }
    await _database.deleteGroup(group.id);
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
    await _load();
    _showSnack('Group deleted');
  }

  Future<void> _deleteFriend(Person person) async {
    final confirmed = await confirmAction(
      context,
      title: 'Delete friend?',
      message: '${person.name} will be removed from your local register.',
    );
    if (!confirmed) {
      return;
    }
    final deleted = await _database.deletePerson(person.id);
    await _load();
    _showSnack(
      deleted
          ? 'Friend deleted'
          : 'Friend has expense history, so they were kept for accurate records',
    );
  }

  Map<String, double> _friendBalances(AppSnapshot snapshot) {
    final balances = <String, double>{};
    for (final expense in snapshot.expenses) {
      final splitAmount = expense.amount / expense.splitWithIds.length;
      if (expense.paidById == 'me') {
        for (final id in expense.splitWithIds.where((id) => id != 'me')) {
          balances[id] = (balances[id] ?? 0) + splitAmount;
        }
      } else if (expense.splitWithIds.contains('me')) {
        balances[expense.paidById] =
            (balances[expense.paidById] ?? 0) - splitAmount;
      }
    }
    return balances;
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }
}

class GroupsPage extends StatelessWidget {
  const GroupsPage({
    required this.snapshot,
    required this.onGroupTap,
    required this.onCreateGroup,
    super.key,
  });

  final AppSnapshot snapshot;
  final ValueChanged<ExpenseGroup> onGroupTap;
  final VoidCallback onCreateGroup;

  @override
  Widget build(BuildContext context) {
    final total = overallBalance(snapshot.expenses);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
      children: [
        BalanceHeader(total: total),
        const SizedBox(height: 18),
        Row(
          children: [
            Text(
              'Your groups',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: _ink,
                fontWeight: FontWeight.w900,
              ),
            ),
            const Spacer(),
            FilledButton.tonalIcon(
              onPressed: onCreateGroup,
              icon: const Icon(Icons.group_add, size: 18),
              label: const Text('Create'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...snapshot.groups.map(
          (group) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GroupTile(
              group: group,
              balance: balanceForGroup(snapshot.expenses, group.id),
              onTap: () => onGroupTap(group),
            ),
          ),
        ),
      ],
    );
  }
}

class OptimizingSplash extends StatelessWidget {
  const OptimizingSplash({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF10352E), Color(0xFF18B99A), Color(0xFF4D73E6)],
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 900),
                  builder: (context, value, child) {
                    return Transform.scale(
                      scale: 0.92 + value * 0.08,
                      child: Opacity(opacity: value, child: child),
                    );
                  },
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
                    ),
                    child: const Icon(
                      Icons.auto_graph,
                      color: Colors.white,
                      size: 46,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'Optimizing your expenses',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Refreshing categories and preparing insights',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 26),
                const SizedBox(
                  width: 180,
                  child: LinearProgressIndicator(
                    color: Colors.white,
                    backgroundColor: Colors.white24,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class BalanceHeader extends StatelessWidget {
  const BalanceHeader({required this.total, super.key});

  final double total;

  @override
  Widget build(BuildContext context) {
    final positive = total >= 0;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _line),
        boxShadow: [
          BoxShadow(
            color: _ink.withValues(alpha: 0.05),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _mint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.account_balance_wallet, color: _mint),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Overall balance',
                  style: TextStyle(color: _ink, fontWeight: FontWeight.w900),
                ),
              ),
              StatusPill(label: positive ? 'owed' : 'owe', positive: positive),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            money(total.abs()),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: positive ? _owed : _owe,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            positive
                ? 'Friends owe you across active groups.'
                : 'You have shares to settle.',
            style: const TextStyle(color: _muted),
          ),
        ],
      ),
    );
  }
}

class GroupTile extends StatelessWidget {
  const GroupTile({
    required this.group,
    required this.balance,
    required this.onTap,
    super.key,
  });

  final ExpenseGroup group;
  final double balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final positive = balance >= 0;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              RoundedIcon(icon: group.icon, color: group.color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.name,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      group.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    positive ? 'you are owed' : 'you owe',
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                  Text(
                    money(balance.abs()),
                    style: TextStyle(
                      color: positive ? _owed : _owe,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FriendsPage extends StatelessWidget {
  const FriendsPage({
    required this.people,
    required this.balances,
    required this.onAddFriend,
    required this.onDeleteFriend,
    super.key,
  });

  final List<Person> people;
  final Map<String, double> balances;
  final VoidCallback onAddFriend;
  final ValueChanged<Person> onDeleteFriend;

  @override
  Widget build(BuildContext context) {
    final friends = people.where((person) => person.id != 'me').toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
      children: [
        Row(
          children: [
            Text(
              'Friends',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: _ink,
                fontWeight: FontWeight.w900,
              ),
            ),
            const Spacer(),
            FilledButton.tonalIcon(
              onPressed: onAddFriend,
              icon: const Icon(Icons.person_add_alt_1, size: 18),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...friends.map(
          (person) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FriendTile(
              person: person,
              balance: balances[person.id] ?? 0,
              onDelete: () => onDeleteFriend(person),
            ),
          ),
        ),
      ],
    );
  }
}

class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({required this.snapshot, super.key});

  final AppSnapshot snapshot;

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  late int _selectedYear;
  late int _selectedMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final years = availableYears(widget.snapshot.expenses);
    _selectedYear = years.contains(now.year) ? now.year : years.last;
    _selectedMonth = now.month;
  }

  @override
  void didUpdateWidget(covariant AnalyticsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final years = availableYears(widget.snapshot.expenses);
    if (!years.contains(_selectedYear)) {
      _selectedYear = years.last;
    }
  }

  @override
  Widget build(BuildContext context) {
    final years = availableYears(widget.snapshot.expenses);
    final monthExpenses = widget.snapshot.expenses.where((expense) {
      return expense.date.year == _selectedYear && expense.date.month == _selectedMonth;
    }).toList();
    final total = monthExpenses.fold<double>(
      0,
      (sum, expense) => sum + expense.amount,
    );
    final byCategory = categoryTotals(monthExpenses);
    final categoryColors = colorsForCategories(byCategory.keys.toList());
    final byMonth = monthlyTotalsForYear(widget.snapshot.expenses, _selectedYear);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _selectedMonth,
                decoration: const InputDecoration(labelText: 'Month'),
                items: List.generate(
                  12,
                  (index) => DropdownMenuItem(
                    value: index + 1,
                    child: Text(monthLabels[index]),
                  ),
                ),
                onChanged: (value) => setState(() => _selectedMonth = value ?? _selectedMonth),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _selectedYear,
                decoration: const InputDecoration(labelText: 'Year'),
                items: years
                    .map((year) => DropdownMenuItem(value: year, child: Text('$year')))
                    .toList(),
                onChanged: (value) => setState(() => _selectedYear = value ?? _selectedYear),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: '${monthLabels[_selectedMonth - 1]} category split',
          trailing: money(total),
          child: Column(
            children: [
              SizedBox(
                height: 220,
                child: CustomPaint(
                  painter: PieChartPainter(
                    values: byCategory.values.toList(),
                    colors: categoryColors,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('Monthly total', style: TextStyle(color: _muted)),
                        Text(
                          money(total),
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w900,
                            fontSize: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (byCategory.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No expenses for this month', style: TextStyle(color: _muted)),
                )
              else
                ...byCategory.entries.mapIndexed(
                  (index, entry) => LegendRow(
                    color: categoryColors[index],
                    label: entry.key,
                    amount: entry.value,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SectionCard(
          title: 'Monthly spend',
          trailing: '$_selectedYear',
          child: SizedBox(
            height: 230,
            child: BarChart(
              values: byMonth,
              selectedMonth: _selectedMonth,
              onMonthTap: (month) => setState(() => _selectedMonth = month),
            ),
          ),
        ),
      ],
    );
  }
}

extension IndexedMapExtension<E> on Iterable<E> {
  Iterable<T> mapIndexed<T>(T Function(int index, E value) transform) sync* {
    var index = 0;
    for (final value in this) {
      yield transform(index++, value);
    }
  }
}

class GroupDetailPage extends StatelessWidget {
  const GroupDetailPage({
    required this.group,
    required this.people,
    required this.expenses,
    required this.balance,
    required this.onEditExpense,
    required this.onDeleteExpense,
    required this.onDeleteGroup,
    required this.onSettle,
    super.key,
  });

  final ExpenseGroup group;
  final List<Person> people;
  final List<Expense> expenses;
  final double balance;
  final ValueChanged<Expense> onEditExpense;
  final ValueChanged<Expense> onDeleteExpense;
  final VoidCallback onDeleteGroup;
  final VoidCallback onSettle;

  @override
  Widget build(BuildContext context) {
    final positive = balance >= 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(group.name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Group options',
            onSelected: (value) {
              if (value == 'delete') {
                onDeleteGroup();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'delete', child: Text('Delete group')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
        children: [
          SectionCard(
            title: group.name,
            trailing: '${group.memberIds.length} members',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    RoundedIcon(icon: group.icon, color: group.color, size: 52),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        positive
                            ? 'You are owed ${money(balance.abs())}'
                            : 'You owe ${money(balance.abs())}',
                        style: TextStyle(
                          color: positive ? _owed : _owe,
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onSettle,
                  icon: const Icon(Icons.handshake_outlined),
                  label: const Text('Settle up'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Expenses',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: _ink,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          ...expenses.map((expense) {
            final payer = people.firstWhere(
              (person) => person.id == expense.paidById,
            );
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ExpenseTile(
                expense: expense,
                payer: payer,
                impact: impactForMe(expense),
                onEdit: () => onEditExpense(expense),
                onDelete: () => onDeleteExpense(expense),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class CreateGroupSheet extends StatefulWidget {
  const CreateGroupSheet({
    required this.people,
    required this.onCreate,
    super.key,
  });

  final List<Person> people;
  final Future<void> Function(String name, List<String> memberIds) onCreate;

  @override
  State<CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<CreateGroupSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _selected = <String>{};

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SheetScaffold(
      title: 'Create group',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Group name',
                prefixIcon: Icon(Icons.groups_rounded),
              ),
              validator: requiredText('Add a group name'),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Members',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: _ink,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(height: 6),
            ...widget.people.map(
              (person) => CheckboxListTile(
                value: _selected.contains(person.id),
                onChanged: (checked) {
                  setState(() {
                    if (checked ?? false) {
                      _selected.add(person.id);
                    } else {
                      _selected.remove(person.id);
                    }
                  });
                },
                title: Text(person.name),
                secondary: Avatar(person: person),
                controlAffinity: ListTileControlAffinity.trailing,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check),
                label: const Text('Create group'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    await widget.onCreate(_nameController.text, _selected.toList());
  }
}

class AddFriendSheet extends StatefulWidget {
  const AddFriendSheet({required this.onAdd, super.key});

  final Future<void> Function(String name) onAdd;

  @override
  State<AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends State<AddFriendSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SheetScaffold(
      title: 'Add friend',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Friend name',
                prefixIcon: Icon(Icons.person_add_alt_1),
              ),
              validator: requiredText('Add a friend name'),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check),
                label: const Text('Save friend'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    await widget.onAdd(_nameController.text);
  }
}

class AddExpenseSheet extends StatefulWidget {
  const AddExpenseSheet({
    required this.groups,
    required this.people,
    required this.onAdd,
    this.expense,
    super.key,
  });

  final List<ExpenseGroup> groups;
  final List<Person> people;
  final Future<void> Function(AddExpenseDraft draft) onAdd;
  final Expense? expense;

  @override
  State<AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<AddExpenseSheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  late String _groupId = widget.expense?.groupId ?? widget.groups.first.id;
  late String _paidById = widget.expense?.paidById ?? 'me';

  @override
  void initState() {
    super.initState();
    final expense = widget.expense;
    if (expense != null) {
      _titleController.text = expense.title;
      _amountController.text = expense.amount.toStringAsFixed(0);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.groups.firstWhere((item) => item.id == _groupId);
    final payers = widget.people
        .where((person) => group.memberIds.contains(person.id))
        .toList();
    if (!group.memberIds.contains(_paidById)) {
      _paidById = group.memberIds.first;
    }

    return SheetScaffold(
      title: widget.expense == null ? 'Add expense' : 'Edit expense',
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              key: ValueKey('group_$_groupId'),
              initialValue: _groupId,
              decoration: const InputDecoration(labelText: 'Group'),
              items: widget.groups
                  .map(
                    (group) => DropdownMenuItem(
                      value: group.id,
                      child: Text(group.name),
                    ),
                  )
                  .toList(),
              onChanged: (value) =>
                  setState(() => _groupId = value ?? _groupId),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Description',
                prefixIcon: Icon(Icons.receipt_long),
              ),
              validator: requiredText('Add a description'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
                prefixIcon: Icon(Icons.currency_rupee),
              ),
              validator: (value) {
                final amount = double.tryParse(value ?? '');
                if (amount == null || amount <= 0) {
                  return 'Enter a valid amount';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('payer_${_groupId}_$_paidById'),
              initialValue: _paidById,
              decoration: const InputDecoration(labelText: 'Paid by'),
              items: payers
                  .map(
                    (person) => DropdownMenuItem(
                      value: person.id,
                      child: Text(person.name),
                    ),
                  )
                  .toList(),
              onChanged: (value) =>
                  setState(() => _paidById = value ?? _paidById),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Split equally with ${group.memberIds.length} people',
                style: const TextStyle(color: _muted),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.check),
                label: Text(widget.expense == null ? 'Save expense' : 'Update expense'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    await widget.onAdd(
      AddExpenseDraft(
        id: widget.expense?.id,
        groupId: _groupId,
        paidById: _paidById,
        title: _titleController.text.trim(),
        amount: double.parse(_amountController.text),
        date: widget.expense?.date,
      ),
    );
  }
}

class SheetScaffold extends StatelessWidget {
  const SheetScaffold({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(18, 16, 18, bottomInset + 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: _ink,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    required this.title,
    required this.trailing,
    required this.child,
    super.key,
  });

  final String title;
  final String trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
                Text(
                  trailing,
                  style: const TextStyle(
                    color: _muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class FriendTile extends StatelessWidget {
  const FriendTile({
    required this.person,
    required this.balance,
    required this.onDelete,
    super.key,
  });

  final Person person;
  final double balance;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final positive = balance >= 0;
    final settled = balance.abs() < 0.01;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Avatar(person: person),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    person.name,
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    settled
                        ? 'settled up'
                        : positive
                        ? 'owes you'
                        : 'you owe',
                    style: const TextStyle(color: _muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            Text(
              settled ? '₹0' : money(balance.abs()),
              style: TextStyle(
                color: settled
                    ? _muted
                    : positive
                    ? _owed
                    : _owe,
                fontWeight: FontWeight.w900,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Friend options',
              onSelected: (value) {
                if (value == 'delete') {
                  onDelete();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ExpenseTile extends StatelessWidget {
  const ExpenseTile({
    required this.expense,
    required this.payer,
    required this.impact,
    required this.onEdit,
    required this.onDelete,
    super.key,
  });

  final Expense expense;
  final Person payer;
  final double impact;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final positive = impact >= 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            RoundedIcon(icon: expense.categoryIcon, color: _mint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    expense.title,
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${payer.name} paid ${money(expense.amount)} • ${expense.category}',
                    style: const TextStyle(color: _muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  positive ? 'lent' : 'borrowed',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
                Text(
                  money(impact.abs()),
                  style: TextStyle(
                    color: positive ? _owed : _owe,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            PopupMenuButton<String>(
              tooltip: 'Expense options',
              onSelected: (value) {
                if (value == 'edit') {
                  onEdit();
                }
                if (value == 'delete') {
                  onDelete();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar({required this.person, super.key});

  final Person person;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      backgroundColor: person.color.withValues(alpha: 0.14),
      foregroundColor: person.color,
      child: Text(
        person.initials,
        style: const TextStyle(fontWeight: FontWeight.w900),
      ),
    );
  }
}

class RoundedIcon extends StatelessWidget {
  const RoundedIcon({
    required this.icon,
    required this.color,
    this.size = 44,
    super.key,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: color),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({required this.label, required this.positive, super.key});

  final String label;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final color = positive ? _owed : _owe;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w900,
          fontSize: 12,
        ),
      ),
    );
  }
}

class LegendRow extends StatelessWidget {
  const LegendRow({
    required this.color,
    required this.label,
    required this.amount,
    super.key,
  });

  final Color color;
  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
            ),
          ),
          Text(money(amount), style: const TextStyle(color: _muted)),
        ],
      ),
    );
  }
}

class PieChartPainter extends CustomPainter {
  const PieChartPainter({required this.values, required this.colors});

  final List<double> values;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (sum, value) => sum + value);
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: math.min(size.width, size.height) / 2 - 8,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 34;
    var start = -math.pi / 2;

    if (total <= 0) {
      paint.color = _line;
      canvas.drawArc(rect, 0, math.pi * 2, false, paint);
      return;
    }

    for (var i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * math.pi * 2;
      paint.color = colors[i % colors.length];
      canvas.drawArc(rect, start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant PieChartPainter oldDelegate) {
    return oldDelegate.values != values || oldDelegate.colors != colors;
  }
}

class BarChart extends StatelessWidget {
  const BarChart({
    required this.values,
    required this.selectedMonth,
    required this.onMonthTap,
    super.key,
  });

  final Map<int, double> values;
  final int selectedMonth;
  final ValueChanged<int> onMonthTap;

  @override
  Widget build(BuildContext context) {
    final maxValue = values.values.fold<double>(1, math.max);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: values.entries.map((entry) {
        final heightFactor = entry.value / maxValue;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onMonthTap(entry.key),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    moneyCompact(entry.value),
                    style: const TextStyle(color: _muted, fontSize: 10),
                  ),
                  const SizedBox(height: 6),
                  Flexible(
                    child: FractionallySizedBox(
                      heightFactor: heightFactor.clamp(0.08, 1),
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        decoration: BoxDecoration(
                          color: entry.key == selectedMonth ? _mint : _blue,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    monthLabels[entry.key - 1],
                    style: TextStyle(
                      color: entry.key == selectedMonth ? _mint : _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

String? Function(String?) requiredText(String message) {
  return (value) {
    if (value == null || value.trim().isEmpty) {
      return message;
    }
    return null;
  };
}

double impactForMe(Expense expense) {
  final share = expense.amount / expense.splitWithIds.length;
  final paid = expense.paidById == 'me' ? expense.amount : 0.0;
  final owes = expense.splitWithIds.contains('me') ? share : 0.0;
  return paid - owes;
}

double balanceForGroup(List<Expense> expenses, String groupId) {
  return expenses
      .where((expense) => expense.groupId == groupId)
      .fold<double>(0, (sum, expense) => sum + impactForMe(expense));
}

double overallBalance(List<Expense> expenses) {
  return expenses.fold<double>(0, (sum, expense) => sum + impactForMe(expense));
}

const monthLabels = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

List<int> availableYears(List<Expense> expenses) {
  final years = expenses.map((expense) => expense.date.year).toSet().toList()
    ..sort();
  if (years.isEmpty) {
    return [DateTime.now().year];
  }
  return years;
}

Map<String, double> categoryTotals(List<Expense> expenses) {
  final totals = <String, double>{};
  for (final expense in expenses) {
    totals[expense.category] = (totals[expense.category] ?? 0) + expense.amount;
  }
  return totals;
}

Map<int, double> monthlyTotalsForYear(List<Expense> expenses, int year) {
  final totals = {for (var month = 1; month <= 12; month++) month: 0.0};
  for (final expense in expenses.where((expense) => expense.date.year == year)) {
    totals[expense.date.month] = (totals[expense.date.month] ?? 0) + expense.amount;
  }
  return totals;
}

List<Color> colorsForCategories(List<String> categories) {
  const palette = [
    _mint,
    _blue,
    _coral,
    Color(0xFFEAA12B),
    Color(0xFFE45C89),
    Color(0xFF6C63FF),
    Color(0xFF607D8B),
  ];
  return [
    for (var index = 0; index < categories.length; index++)
      palette[index % palette.length],
  ];
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(backgroundColor: _owe),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return result ?? false;
}

String money(double amount) {
  final rounded = amount.round();
  final text = rounded.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d\d)+\d$)'),
    (match) => '${match[1]},',
  );
  return '₹$text';
}

String moneyCompact(double amount) {
  if (amount >= 100000) {
    return '₹${(amount / 100000).toStringAsFixed(1)}L';
  }
  if (amount >= 1000) {
    return '₹${(amount / 1000).toStringAsFixed(1)}k';
  }
  return money(amount);
}
