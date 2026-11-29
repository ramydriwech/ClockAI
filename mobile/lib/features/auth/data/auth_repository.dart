import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import 'auth_models.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(apiClientProvider));
});

class AuthRepository {
  AuthRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<AuthUser> signup({
    required String fullName,
    required String email,
    required String password,
    required String role,
  }) async {
    final response = await _apiClient.post(
      '/auth/signup',
      data: {
        'full_name': fullName,
        'email': email,
        'password': password,
        'role': role,
      },
    );

    return AuthUser.fromJson(response.data as Map<String, dynamic>);
  }

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final response = await _apiClient.post(
      '/auth/login',
      data: {'email': email, 'password': password},
    );

    return AuthSession.fromJson(response.data as Map<String, dynamic>);
  }
}
