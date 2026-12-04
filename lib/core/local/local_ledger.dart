import 'dart:math' as math;
import 'package:uuid/uuid.dart';
import '../../features/transactions/data/transaction_categories.dart';
import '../../l10n/generated/app_localizations_en.dart';
import '../utils/reporting_period.dart';

class LocalLedgerError implements Exception {
  LocalLedgerError(this.message, [this.status = 400]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

typedef Row = Map<String, dynamic>;

/// Local domain operations share one atomic storage transaction. All money is
/// integer KHR; transfers are separate from income/expense records.
class LocalLedger {
  static const tables = [
    'wallets',
    'categories',
    'transactions',
    'transfers',
    'budgets',
    'recurring',
    'savings-goals',
    'notifications',
  ];
  static const _uuid = Uuid();
  static String _now() => DateTime.now().toUtc().toIso8601String();
  static Row empty() => {
    'schemaVersion': 1,
    'profile': {
      'id': 'local:${_uuid.v4()}',
      'email': '',
      'isLocal': true,
      'fullName': 'My Wallet',
      'createdAt': _now(),
    },
    for (final name in tables) name: <dynamic>[],
    'categories': [
      for (final pair in [
        (expenseCategories, 'expense'),
        (incomeCategories, 'income'),
      ])
        for (final c in pair.$1)
          {
            'id': _uuid.v4(),
            'slug': c.id,
            'name': c.labelOf(AppLocalizationsEn()),
            'type': pair.$2,
            'isSystem': true,
          },
    ],
  };
  static List<Row> rows(Row s, String table) => (s[table] as List).cast<Row>();

  static List<Row> transactionHistory(Row s) =>
      rows(s, 'transactions').toList()..sort(_newestFirst);

  static int _newestFirst(Row a, Row b) {
    final byDate = DateTime.parse(
      b['date'] as String,
    ).compareTo(DateTime.parse(a['date'] as String));
    return byDate == 0
        ? (b['id'] as String).compareTo(a['id'] as String)
        : byDate;
  }

  static Row find(Row s, String table, dynamic id) => rows(s, table).firstWhere(
    (r) => r['id'] == id,
    orElse: () => throw LocalLedgerError('Record not found', 404),
  );
  static String text(dynamic value, int max) {
    if (value is! String || value.trim().isEmpty || value.length > max) {
      throw LocalLedgerError('Invalid text');
    }
    return value;
  }

  static int money(dynamic value, {bool zero = false, bool negative = false}) {
    if (value is! int ||
        value.abs() > 9007199254740991 ||
        (!negative && value < (zero ? 0 : 1))) {
      throw LocalLedgerError('Invalid amount');
    }
    return value;
  }

  static void date(dynamic value) {
    if (value is! String || DateTime.tryParse(value) == null) {
      throw LocalLedgerError('Invalid date');
    }
  }

  static void kind(dynamic value, List<String> values) {
    if (!values.contains(value)) throw LocalLedgerError('Invalid type');
  }

  static void _month(dynamic value) {
    if (value is! String ||
        !RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(value)) {
      throw LocalLedgerError('Invalid month');
    }
  }

  static void _optional(Row r, String key, int max) {
    if (r[key] != null &&
        (r[key] is! String || (r[key] as String).length > max)) {
      throw LocalLedgerError('Invalid $key');
    }
  }

  /// The same schema checks protect disk reads, mutations and backup imports.
  /// No partially restored or dangling finance records can be committed.
  static void validate(Row s) {
    if (s['schemaVersion'] != 1 || s['profile'] is! Row) {
      throw LocalLedgerError('Unsupported ledger');
    }
    final p = s['profile'] as Row;
    if (!(p['id'] is String && (p['id'] as String).startsWith('local:')) ||
        p['isLocal'] != true ||
        p['email'] != '') {
      throw LocalLedgerError('Invalid local profile');
    }
    text(p['fullName'], 120);
    date(p['createdAt']);
    _optional(p, 'phone', 40);
    final ids = <String, Set<String>>{};
    for (final table in tables) {
      if (s[table] is! List || (s[table] as List).length > 100000) {
        throw LocalLedgerError('Invalid table');
      }
      ids[table] = {};
      for (final entry in s[table] as List) {
        if (entry is! Row ||
            !Uuid.isValidUUID(
              fromString: entry['id'] is String ? entry['id'] as String : '',
            )) {
          throw LocalLedgerError('Invalid record');
        }
        if (!ids[table]!.add(entry['id'] as String)) {
          throw LocalLedgerError('Duplicate ID');
        }
      }
    }
    void reference(Row r, String field, String table) {
      if (!ids[table]!.contains(r[field])) {
        throw LocalLedgerError('Invalid $field');
      }
    }

    var primary = 0;
    for (final r in rows(s, 'wallets')) {
      text(r['name'], 80);
      kind(r['kind'], ['bank', 'cash', 'ewallet']);
      money(r['balanceKhr'], zero: true, negative: true);
      if (r['isPrimary'] is! bool) {
        throw LocalLedgerError('Invalid primary wallet');
      }
      if (r['isPrimary'] == true) primary++;
      for (final k in ['brandColor', 'accountLast4', 'shortCode']) {
        _optional(r, k, 80);
      }
    }
    if (primary > 1) throw LocalLedgerError('Duplicate primary wallet');
    final slugs = <String>{};
    for (final r in rows(s, 'categories')) {
      text(r['slug'], 40);
      text(r['name'], 60);
      kind(r['type'], ['income', 'expense']);
      if (r['isSystem'] is! bool || !slugs.add(r['slug'] as String)) {
        throw LocalLedgerError('Invalid category');
      }
      _optional(r, 'icon', 80);
      _optional(r, 'color', 20);
    }
    for (final table in ['transactions', 'recurring']) {
      for (final r in rows(s, table)) {
        text(r['title'], 120);
        money(r['amountKhr']);
        kind(r['type'], ['income', 'expense']);
        reference(r, 'walletId', 'wallets');
        reference(r, 'categoryId', 'categories');
        if (find(s, 'categories', r['categoryId'])['type'] != r['type']) {
          throw LocalLedgerError('Category type mismatch');
        }
        _optional(r, 'note', 500);
        if (table == 'transactions') {
          date(r['date']);
        } else {
          date(r['nextDue']);
          kind(r['frequency'], ['weekly', 'monthly']);
          if (r['anchorDay'] is! int ||
              (r['anchorDay'] as int) < 1 ||
              (r['anchorDay'] as int) > 31) {
            throw LocalLedgerError('Invalid recurrence');
          }
        }
      }
    }
    for (final r in rows(s, 'transfers')) {
      reference(r, 'fromWalletId', 'wallets');
      reference(r, 'toWalletId', 'wallets');
      if (r['fromWalletId'] == r['toWalletId']) {
        throw LocalLedgerError('Choose different wallets');
      }
      money(r['amountKhr']);
      date(r['date']);
      _optional(r, 'note', 500);
    }
    final budgetKeys = <String>{};
    for (final r in rows(s, 'budgets')) {
      reference(r, 'categoryId', 'categories');
      _month(r['month']);
      money(r['limitKhr']);
      if (find(s, 'categories', r['categoryId'])['type'] != 'expense' ||
          !budgetKeys.add('${r['month']}:${r['categoryId']}')) {
        throw LocalLedgerError('Invalid budget');
      }
    }
    for (final r in rows(s, 'savings-goals')) {
      text(r['name'], 80);
      money(r['targetKhr']);
      money(r['savedKhr'], zero: true);
      _optional(r, 'icon', 80);
      _optional(r, 'color', 20);
    }
    for (final r in rows(s, 'notifications')) {
      date(r['createdAt']);
      if (r['read'] is! bool || r['data'] is! Row) {
        throw LocalLedgerError('Invalid notification');
      }
      text(r['type'], 80);
      _optional(r, 'title', 200);
      _optional(r, 'body', 2000);
      final d = r['data'] as Row;
      switch (r['type']) {
        case 'recurring_posted':
          money(d['count'], zero: true);
        case 'savings_milestone':
          text(d['name'], 80);
          money(d['pct'], zero: true);
        case 'budget_alert':
          text(d['category'], 60);
        case 'insight':
          text(d['periodKey'], 40);
          money(d['spentKhr'], zero: true);
          money(d['count'], zero: true);
      }
    }
  }

  static Row _new(Row data, {String? id}) => {
    ...data,
    'id': id ?? _uuid.v4(),
    'createdAt': _now(),
  };
  static void notify(Row s, String type, Row data) {
    final list = s['notifications'] as List;
    list.insert(
      0,
      _new({
        'type': type,
        'data': data,
        'read': false,
        'title': '',
        'body': '',
      }),
    );
    if (list.length > 500) list.removeLast();
  }

  static int _spent(Row s, Row b) => rows(s, 'transactions')
      .where(
        (t) =>
            t['type'] == 'expense' &&
            t['categoryId'] == b['categoryId'] &&
            reportingMonth(DateTime.parse(t['date'] as String)) == b['month'],
      )
      .fold(0, (sum, t) => sum + (t['amountKhr'] as int));
  static void _budgetAlerts(Row s) {
    for (final b in rows(s, 'budgets')) {
      final spent = _spent(s, b);
      if (spent >= (b['limitKhr'] as int) && b['alerted'] != true) {
        b['alerted'] = true;
        notify(s, 'budget_alert', {
          'category': find(s, 'categories', b['categoryId'])['name'],
        });
      }
    }
  }

  static void _effect(Row s, Row t, int direction) {
    final w = find(s, 'wallets', t['walletId']);
    w['balanceKhr'] =
        (w['balanceKhr'] as int) +
        direction * (t['type'] == 'income' ? 1 : -1) * money(t['amountKhr']);
  }

  static Object? request(
    Row s,
    String method,
    String path,
    Row data,
    Row query,
  ) {
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    final table = parts.first;
    final id = parts.length > 1 ? parts[1] : null;
    if (path == '/fx/rates' && method == 'GET') {
      return {'khrPerUsd': 4100.0, 'source': 'fallback'};
    }
    if (path == '/recurring/run' && method == 'POST') return _run(s);
    if (path == '/notifications/read-all' && method == 'POST') {
      for (final r in rows(s, 'notifications')) {
        r['read'] = true;
      }
      return {'success': true};
    }
    if (path == '/notifications/insight' && method == 'POST') {
      if (rows(s, 'notifications').any(
        (r) =>
            r['type'] == 'insight' &&
            (r['data'] as Row)['periodKey'] == data['periodKey'],
      )) {
        return {'created': false};
      }
      notify(s, 'insight', data);
      return {'created': true};
    }
    if (!tables.contains(table)) {
      throw LocalLedgerError('Unavailable in device mode', 404);
    }
    final list = s[table] as List;
    if (method == 'GET') {
      if (id != null) return find(s, table, id);
      var result = rows(s, table).toList();
      if (table == 'transactions' || table == 'transfers') {
        if (query['walletId'] != null) {
          result = result
              .where(
                (r) =>
                    r['walletId'] == query['walletId'] ||
                    r['fromWalletId'] == query['walletId'] ||
                    r['toWalletId'] == query['walletId'],
              )
              .toList();
        }
        result.sort(_newestFirst);
      }
      if (table == 'transactions') {
        final page = (query['page'] as int? ?? 1).clamp(1, 100000);
        final limit = (query['limit'] as int? ?? 200).clamp(1, 200);
        return {
          'data': result.skip((page - 1) * limit).take(limit).toList(),
          'meta': {
            'page': page,
            'limit': limit,
            'total': result.length,
            'totalPages': (result.length / limit).ceil(),
          },
        };
      }
      if (table == 'budgets') {
        final month = query['month'] ?? reportingMonth(DateTime.now());
        _month(month);
        return {
          'month': month,
          'budgets': [
            for (final b in result.where((b) => b['month'] == month))
              {...b, 'spentKhr': _spent(s, b)},
          ],
        };
      }
      if (table == 'notifications') return result.take(100).toList();
      return result;
    }
    if (method == 'PATCH' && path == '/wallets/reorder') {
      final ids = (data['ids'] as List).cast<String>();
      if (ids.toSet().length != list.length ||
          !ids.toSet().containsAll(
            rows(s, table).map((r) => r['id'] as String),
          )) {
        throw LocalLedgerError('Invalid wallet order');
      }
      s[table] = [for (final id in ids) find(s, table, id)];
      return s[table];
    }
    final previous = id == null ? null : find(s, table, id);
    if (table == 'notifications') {
      if (method == 'PATCH' && parts.length == 3 && parts[2] == 'read') {
        previous!['read'] = true;
        return previous;
      }
      throw LocalLedgerError('Unsupported operation');
    }
    if (method == 'DELETE') {
      if (table == 'wallets' &&
          ['transactions', 'recurring', 'transfers'].any(
            (t) => rows(s, t).any(
              (r) =>
                  r['walletId'] == id ||
                  r['fromWalletId'] == id ||
                  r['toWalletId'] == id,
            ),
          )) {
        throw LocalLedgerError('Wallet has transactions', 409);
      }
      if (table == 'categories') {
        if (previous!['isSystem'] == true) {
          throw LocalLedgerError('System category is read only');
        }
        if ([
          'transactions',
          'recurring',
          'budgets',
        ].any((t) => rows(s, t).any((r) => r['categoryId'] == id))) {
          throw LocalLedgerError('Category is in use', 409);
        }
      }
      if (table == 'transactions') _effect(s, previous!, -1);
      if (table == 'transfers') {
        throw LocalLedgerError('Transfers cannot be deleted');
      }
      list.remove(previous);
      return {'success': true};
    }
    if (!['POST', 'PATCH', 'PUT'].contains(method) ||
        (method != 'POST' && previous == null)) {
      throw LocalLedgerError('Unsupported operation');
    }
    // Only whitelisted business fields enter the canonical document.
    const fields = {
      'wallets': [
        'name',
        'kind',
        'balanceKhr',
        'brandColor',
        'accountLast4',
        'shortCode',
        'isPrimary',
      ],
      'categories': ['slug', 'name', 'type', 'icon', 'color'],
      'transactions': [
        'walletId',
        'categoryId',
        'title',
        'amountKhr',
        'type',
        'note',
        'date',
      ],
      'transfers': ['fromWalletId', 'toWalletId', 'amountKhr', 'date', 'note'],
      'recurring': [
        'walletId',
        'categoryId',
        'title',
        'amountKhr',
        'type',
        'note',
        'frequency',
        'nextDue',
      ],
      'budgets': ['categoryId', 'month', 'limitKhr'],
      'savings-goals': ['name', 'targetKhr', 'savedKhr', 'icon', 'color'],
    };
    if (table == 'savings-goals' &&
        parts.length == 3 &&
        parts[2] == 'add-funds' &&
        method == 'POST') {
      final old = previous!['savedKhr'] as int;
      final target = money(previous['targetKhr']);
      previous['savedKhr'] = old + money(data['amountKhr']);
      for (final pct in [50, 100]) {
        if (old * 100 < target * pct &&
            (previous['savedKhr'] as int) * 100 >= target * pct) {
          notify(s, 'savings_milestone', {
            'name': previous['name'],
            'pct': pct,
          });
        }
      }
      return previous;
    }
    if (parts.length > 2) throw LocalLedgerError('Unsupported operation');
    if (table == 'budgets' && previous == null) {
      final matching = rows(s, table)
          .where(
            (r) =>
                r['month'] == data['month'] &&
                r['categoryId'] == data['categoryId'],
          )
          .firstOrNull;
      if (matching != null) {
        matching['limitKhr'] = data['limitKhr'];
        _budgetAlerts(s);
        return matching;
      }
    }
    if (table == 'categories' && previous?['isSystem'] == true) {
      throw LocalLedgerError('System category is read only');
    }
    if (table == 'transfers' && previous != null) {
      throw LocalLedgerError('Transfers cannot be edited');
    }
    final writableFields = fields[table]!;
    String? requestId;
    final suppliedRequestId = data['requestId'];
    if (table == 'transactions' &&
        method == 'POST' &&
        id == null &&
        suppliedRequestId != null) {
      if (suppliedRequestId is! String ||
          !Uuid.isValidUUID(fromString: suppliedRequestId)) {
        throw LocalLedgerError('Invalid transaction save ID');
      }
      // Use the caller's save ID as the transaction ID so a retry can find
      // the committed expense after the encrypted ledger is reopened.
      requestId = suppliedRequestId.toLowerCase();
      final saved = rows(
        s,
        table,
      ).where((r) => r['id'] == requestId).firstOrNull;
      if (saved != null) {
        if (writableFields.any((field) => saved[field] != data[field])) {
          throw LocalLedgerError(
            'This save ID was used for another transaction',
            409,
          );
        }
        return saved;
      }
    }
    final previousDue = previous?['nextDue'] as String?;
    final row = previous ?? _new({}, id: requestId);
    if (table == 'transactions' && previous != null) _effect(s, previous, -1);
    for (final key in writableFields) {
      if (data.containsKey(key)) row[key] = data[key];
    }
    if (previous == null) {
      if (table == 'wallets') {
        row.putIfAbsent('isPrimary', () => list.isEmpty);
        row.putIfAbsent('balanceKhr', () => 0);
      }
      if (table == 'categories') row['isSystem'] = false;
      if (table == 'savings-goals') row.putIfAbsent('savedKhr', () => 0);
      list.add(row);
    }
    if (table == 'wallets' && row['isPrimary'] == true) {
      for (final w in rows(s, table)) {
        if (w['id'] != row['id']) w['isPrimary'] = false;
      }
    }
    if (table == 'transactions') {
      _effect(s, row, 1);
      _budgetAlerts(s);
    }
    if (table == 'recurring' && data.containsKey('nextDue')) {
      date(row['nextDue']);
      final nextDue = DateTime.parse(row['nextDue'] as String);
      if (previousDue == null ||
          !nextDue.isAtSameMomentAs(DateTime.parse(previousDue))) {
        row['anchorDay'] = reportingDate(nextDue).day;
      }
    }
    if (table == 'transfers') {
      if (row['fromWalletId'] == row['toWalletId']) {
        throw LocalLedgerError('Choose different wallets');
      }
      final from = find(s, 'wallets', row['fromWalletId']);
      final to = find(s, 'wallets', row['toWalletId']);
      final amount = money(row['amountKhr']);
      if ((from['balanceKhr'] as int) < amount) {
        throw LocalLedgerError('Insufficient funds', 409);
      }
      from['balanceKhr'] = (from['balanceKhr'] as int) - amount;
      to['balanceKhr'] = (to['balanceKhr'] as int) + amount;
    }
    row['updatedAt'] = _now();
    return row;
  }

  static Row _run(Row s) {
    var posted = 0;
    var rulesRun = 0;
    final now = DateTime.now().toUtc();
    for (final rule in rows(s, 'recurring')) {
      var due = DateTime.parse(rule['nextDue'] as String).toUtc();
      var n = 0;
      while (!due.isAfter(now) && n < 120) {
        final tx = _new({
          for (final k in [
            'walletId',
            'categoryId',
            'title',
            'amountKhr',
            'type',
            'note',
          ])
            k: rule[k],
          'date': due.toIso8601String(),
        });
        (s['transactions'] as List).add(tx);
        _effect(s, tx, 1);
        n++;
        posted++;
        if (rule['frequency'] == 'weekly') {
          due = due.add(const Duration(days: 7));
        } else {
          final local = reportingDate(due);
          final last = DateTime.utc(local.year, local.month + 2, 0).day;
          due = DateTime.utc(
            local.year,
            local.month + 1,
            math.min(rule['anchorDay'] as int, last),
            local.hour,
            local.minute,
            local.second,
            local.millisecond,
            local.microsecond,
          ).subtract(const Duration(hours: 7));
        }
      }
      rule['nextDue'] = due.toIso8601String();
      if (n > 0) rulesRun++;
    }
    if (posted > 0) {
      notify(s, 'recurring_posted', {'count': posted});
      _budgetAlerts(s);
    }
    return {'posted': posted, 'rulesRun': rulesRun};
  }
}
