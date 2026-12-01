import '../local/local_api_client.dart';
import '../local/local_store.dart';
import '../providers/account_session_provider.dart';
import 'package:apsara_wallet_mobile/core/networks/exceptions/api_exception.dart';
import 'package:apsara_wallet_mobile/core/networks/models/api_response.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dio_client.dart';

final cloudApiClientProvider = Provider<ApiClient>((ref) {
  final dio = ref.watch(dioProvider);
  return ApiClient(dio);
});

final apiClientProvider = Provider<ApiClient>((ref) {
  if (ref.watch(accountSessionProvider)?.startsWith('local:') == true) {
    return LocalApiClient(ref.watch(localStoreProvider));
  }
  return ref.watch(cloudApiClientProvider);
});

class ApiClient {
  ApiClient(this._dio);

  final Dio _dio;

  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final response = await _dio.get<T>(path, queryParameters: query);
      return ApiResponse<T>(
        success: true,
        message: 'Success',
        data: response.data,
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      final error = ApiException.fromDioException(e);
      return ApiResponse<T>(
        success: false,
        message: error.message,
        statusCode: e.response?.statusCode,
      );
    } catch (e) {
      return ApiResponse<T>(success: false, message: e.toString());
    }
  }

  Future<ApiResponse<T>> post<T>(String path, {dynamic data}) async {
    try {
      final response = await _dio.post<T>(path, data: data);
      return ApiResponse<T>(
        success: true,
        message: 'Success',
        data: response.data,
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      final error = ApiException.fromDioException(e);
      return ApiResponse<T>(
        success: false,
        message: error.message,
        statusCode: e.response?.statusCode,
      );
    } catch (e) {
      return ApiResponse<T>(success: false, message: e.toString());
    }
  }

  Future<ApiResponse<T>> put<T>(String path, {dynamic data}) async {
    try {
      final response = await _dio.put<T>(path, data: data);
      return ApiResponse<T>(
        success: true,
        message: 'Success',
        data: response.data,
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      final error = ApiException.fromDioException(e);
      return ApiResponse<T>(
        success: false,
        message: error.message,
        statusCode: e.response?.statusCode,
      );
    } catch (e) {
      return ApiResponse<T>(success: false, message: e.toString());
    }
  }

  Future<ApiResponse<T>> patch<T>(String path, {dynamic data}) async {
    try {
      final response = await _dio.patch<T>(path, data: data);
      return ApiResponse<T>(
        success: true,
        message: 'Success',
        data: response.data,
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      final error = ApiException.fromDioException(e);
      return ApiResponse<T>(
        success: false,
        message: error.message,
        statusCode: e.response?.statusCode,
      );
    } catch (e) {
      return ApiResponse<T>(success: false, message: e.toString());
    }
  }

  Future<ApiResponse<T>> delete<T>(String path, {dynamic data}) async {
    try {
      final response = await _dio.delete<T>(path, data: data);
      return ApiResponse<T>(
        success: true,
        message: 'Success',
        data: response.data,
        statusCode: response.statusCode,
      );
    } on DioException catch (e) {
      final error = ApiException.fromDioException(e);
      return ApiResponse<T>(
        success: false,
        message: error.message,
        statusCode: e.response?.statusCode,
      );
    } catch (e) {
      return ApiResponse<T>(success: false, message: e.toString());
    }
  }
}
