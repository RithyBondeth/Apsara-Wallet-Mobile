import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:apsara_wallet_mobile/core/enums/transaction_enum.dart';
import 'package:apsara_wallet_mobile/core/local/local_api_client.dart';
import 'package:apsara_wallet_mobile/core/networks/api_client.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_categories.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_record.dart';

/// Transaction as returned by `GET /transactions` (ids are backend UUIDs).
class ApiTransaction {
  const ApiTransaction({
    required this.id,
    required this.walletId,
    required this.categoryId,
    required this.title,
    required this.amountKhr,
    required this.type,
    required this.date,
    this.note,
  });

  final String id;
  final String walletId;
  final String categoryId;
  final String title;
  final int amountKhr;
  final String type; // 'income' | 'expense'
  final String date; // ISO 8601
  final String? note;

  factory ApiTransaction.fromJson(Map<String, dynamic> json) => ApiTransaction(
    id: json['id'] as String,
    walletId: json['walletId'] as String,
    categoryId: json['categoryId'] as String,
    title: json['title'] as String,
    amountKhr: (json['amountKhr'] as num).toInt(),
    type: json['type'] as String,
    date: json['date'] as String,
    note: json['note'] as String?,
  );

  /// Maps to the app's [TransactionRecord]. [walletName] is resolved from the
  /// wallet list and [categorySlug] from the [CategoryIndex]; both fall back
  /// gracefully so an unknown id never crashes the ledger.
  TransactionRecord toRecord({
    required String walletName,
    required TxCategory category,
  }) {
    return TransactionRecord(
      id: id,
      title: title,
      category: category,
      walletName: walletName,
      walletId: walletId,
      date: DateTime.parse(date).toLocal(),
      amountKhr: amountKhr,
      type: ETransactionType.values.byName(type),
      note: note,
    );
  }
}

class TransactionApi {
  TransactionApi(this._api);

  final ApiClient _api;

  /// Rows per request. The API caps `limit` at 200.
  static const int pageSize = 200;

  /// The user's whole ledger as raw transaction JSON, newest first.
  ///
  /// Cloud reads follow the server cursor or fall back to numbered pages on
  /// older API versions. A failed read never replaces the cached snapshot.
  Future<List<dynamic>> fetchRaw() async {
    final api = _api;
    if (api is LocalApiClient) return api.fetchTransactionHistory();

    final all = <dynamic>[];
    final seenIds = <String>{};
    final seenCursors = <String>{};
    String? cursor;
    int? expectedTotal;
    var page = 1;
    while (true) {
      final res = await api.get<Map<String, dynamic>>(
        '/transactions',
        query: {
          if (cursor == null) 'page': page else 'cursor': cursor,
          'limit': pageSize,
        },
      );
      if (!res.success || res.data == null) throw Exception(res.message);
      final data = res.data!['data'];
      if (data is! List) {
        throw const FormatException('Invalid transaction page');
      }
      for (final row in data) {
        final id = row is Map ? row['id'] : null;
        if (id is! String || !seenIds.add(id)) {
          throw const FormatException('Invalid or repeated transaction ID');
        }
      }
      all.addAll(data);

      final meta = res.data!['meta'];
      if (meta is Map && meta.containsKey('nextCursor')) {
        final next = meta['nextCursor'];
        if (next == null) return all;
        if (next is! String ||
            next.isEmpty ||
            data.isEmpty ||
            !seenCursors.add(next)) {
          throw const FormatException('Invalid transaction cursor');
        }
        cursor = next;
        continue;
      }
      if (cursor != null) {
        throw const FormatException('Missing transaction cursor');
      }

      final total = meta is Map ? meta['total'] : null;
      if (total is int) expectedTotal ??= total;
      if (expectedTotal != null && total != expectedTotal) {
        throw const FormatException('Transaction count changed during load');
      }
      final totalPages = meta is Map ? meta['totalPages'] : null;
      if (totalPages is int ? page >= totalPages : data.length < pageSize) {
        if (expectedTotal != null && all.length != expectedTotal) {
          throw const FormatException('Incomplete transaction history');
        }
        return all;
      }
      if (data.isEmpty) {
        throw const FormatException('Incomplete transaction history');
      }
      page++;
    }
  }

  Future<bool> create({
    String? requestId,
    required String title,
    required String walletId,
    required String categoryId,
    required int amountKhr,
    required ETransactionType type,
    required DateTime date,
    String? note,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/transactions',
      data: {
        'requestId': ?requestId,
        'title': title,
        'walletId': walletId,
        'categoryId': categoryId,
        'amountKhr': amountKhr,
        'type': type.name,
        'date': date.toUtc().toIso8601String(),
        if (note != null && note.isNotEmpty) 'note': note,
      },
    );
    return res.success;
  }

  Future<bool> update({
    required String id,
    required String title,
    required String walletId,
    required String categoryId,
    required int amountKhr,
    required ETransactionType type,
    required DateTime date,
    String? note,
  }) async {
    final res = await _api.patch<Map<String, dynamic>>(
      '/transactions/$id',
      data: {
        'title': title,
        'walletId': walletId,
        'categoryId': categoryId,
        'amountKhr': amountKhr,
        'type': type.name,
        'date': date.toUtc().toIso8601String(),
        'note': note,
      },
    );
    return res.success;
  }

  Future<bool> delete(String id) async {
    final res = await _api.delete<Map<String, dynamic>>('/transactions/$id');
    return res.success;
  }
}

final transactionApiProvider = Provider<TransactionApi>(
  (ref) => TransactionApi(ref.watch(apiClientProvider)),
);
