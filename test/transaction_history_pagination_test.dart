import 'package:apsara_wallet_mobile/core/networks/api_client.dart';
import 'package:apsara_wallet_mobile/core/networks/models/api_response.dart';
import 'package:apsara_wallet_mobile/features/transactions/data/transaction_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _PagedLedger extends ApiClient {
  _PagedLedger({required this.useCursors, this.repeatPage = false})
    : super(Dio());

  static const total = 10001;
  final bool useCursors;
  final bool repeatPage;
  int requests = 0;

  @override
  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    requests++;
    final limit = query!['limit'] as int;
    final page = query['page'] as int? ?? int.parse(query['cursor'] as String);
    final start = repeatPage && page > 1 ? 0 : (page - 1) * limit;
    final end = (start + limit).clamp(0, total);
    final body = <String, dynamic>{
      'data': [
        for (var index = start; index < end; index++)
          {'id': 'transaction-$index'},
      ],
      'meta': useCursors
          ? {'nextCursor': end < total ? '${page + 1}' : null}
          : {'total': total, 'totalPages': (total / limit).ceil()},
    };
    return ApiResponse<T>(success: true, message: 'OK', data: body as T);
  }
}

void main() {
  for (final useCursors in [true, false]) {
    test('loads all pages beyond 10,000 rows (cursor: $useCursors)', () async {
      final client = _PagedLedger(useCursors: useCursors);
      final rows = await TransactionApi(client).fetchRaw();
      expect(rows, hasLength(_PagedLedger.total));
      expect(rows.last, {'id': 'transaction-10000'});
      expect(client.requests, 51);
    });
  }

  test(
    'a repeated page fails the load instead of returning partial data',
    () async {
      final client = _PagedLedger(useCursors: true, repeatPage: true);
      await expectLater(
        TransactionApi(client).fetchRaw(),
        throwsA(isA<FormatException>()),
      );
      expect(client.requests, 2);
    },
  );
}
