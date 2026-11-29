import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/token_storage.dart';

final dioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 25),
      receiveTimeout: const Duration(seconds: 120),
    ),
  );
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(ref.watch(dioProvider), ref.watch(tokenStorageProvider));
});

class ApiClient {
  ApiClient(this._dio, this._tokenStorage);

  final Dio _dio;
  final TokenStorage _tokenStorage;

  Future<Response<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool authenticated = false,
  }) async {
    final options = await _buildOptions(authenticated);
    return _dio.get<dynamic>(
      path,
      queryParameters: queryParameters,
      options: options,
    );
  }

  Future<Response<dynamic>> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    bool authenticated = false,
  }) async {
    final options = await _buildOptions(authenticated);
    return _dio.post<dynamic>(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
    );
  }

  Future<Options?> _buildOptions(bool authenticated) async {
    if (!authenticated) {
      return null;
    }

    final token = await _tokenStorage.readToken();
    if (token == null || token.isEmpty) {
      throw StateError('Authentication token is not available.');
    }

    return Options(headers: {'Authorization': 'Bearer $token'});
  }
}

String extractApiError(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      final detail = data['detail'];
      if (detail is String && detail.isNotEmpty) {
        return detail;
      }

      if (detail is List) {
        final messages = <String>[];
        for (final item in detail) {
          if (item is Map<String, dynamic>) {
            final msg = item['msg'];
            if (msg is String && msg.isNotEmpty) {
              messages.add(msg.replaceFirst('Value error, ', '').trim());
            }
          }
        }

        if (messages.isNotEmpty) {
          return messages.join('\n');
        }
      }
    }

    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.connectionError) {
      return 'Unable to reach server. Please check your connection.';
    }

    return error.message ?? 'Network request failed.';
  }

  return error.toString();
}
