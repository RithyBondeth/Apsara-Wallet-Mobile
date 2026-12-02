import 'package:dio/dio.dart';
import '../networks/api_client.dart';
import '../networks/models/api_response.dart';
import 'local_ledger.dart';
import 'local_store.dart';

/// Adapts the shared feature repositories to the device ledger. It never uses
/// Dio, tokens or a remote fallback: local and cloud writes cannot mix.
class LocalApiClient extends ApiClient {
  LocalApiClient(this.store) : super(Dio());
  final LocalStore store;

  Future<List<Row>> fetchTransactionHistory() =>
      store.transaction(LocalLedger.transactionHistory, write: false);

  Future<ApiResponse<T>> _request<T>(
    String method,
    String path, {
    dynamic data,
    Map<String, dynamic>? query,
  }) async {
    try {
      final result = await store.transaction(
        (s) => LocalLedger.request(
          s,
          method,
          path,
          data as Map<String, dynamic>? ?? {},
          query ?? {},
        ),
        write: method != 'GET',
      );
      return ApiResponse<T>(
        success: true,
        message: 'Success',
        data: result as T,
        statusCode: 200,
      );
    } on LocalLedgerError catch (e) {
      return ApiResponse<T>(
        success: false,
        message: e.message,
        statusCode: e.status,
      );
    } catch (_) {
      return ApiResponse<T>(
        success: false,
        message: 'Unable to read or save device data',
      );
    }
  }

  @override
  Future<ApiResponse<T>> get<T>(String path, {Map<String, dynamic>? query}) =>
      _request<T>('GET', path, query: query);
  @override
  Future<ApiResponse<T>> post<T>(String path, {dynamic data}) =>
      _request<T>('POST', path, data: data);
  @override
  Future<ApiResponse<T>> patch<T>(String path, {dynamic data}) =>
      _request<T>('PATCH', path, data: data);
  @override
  Future<ApiResponse<T>> put<T>(String path, {dynamic data}) =>
      _request<T>('PUT', path, data: data);
  @override
  Future<ApiResponse<T>> delete<T>(String path, {dynamic data}) =>
      _request<T>('DELETE', path, data: data);
}
