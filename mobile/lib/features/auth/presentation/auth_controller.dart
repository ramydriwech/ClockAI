import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/token_storage.dart';
import '../data/auth_models.dart';
import '../data/auth_repository.dart';

final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthUser?>(AuthController.new);

class AuthController extends AsyncNotifier<AuthUser?> {
  late final AuthRepository _repository;
  late final TokenStorage _tokenStorage;

  @override
  Future<AuthUser?> build() async {
    _repository = ref.read(authRepositoryProvider);
    _tokenStorage = ref.read(tokenStorageProvider);

    final userJson = await _tokenStorage.readUser();
    if (userJson == null) {
      return null;
    }

    return AuthUser.fromJson(userJson);
  }

  Future<void> login({required String email, required String password}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final session = await _repository.login(email: email, password: password);
      await _tokenStorage.saveSession(
        token: session.accessToken,
        userJson: session.user.toJson(),
      );
      return session.user;
    });
  }

  Future<void> signup({
    required String fullName,
    required String email,
    required String password,
    required String role,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await _repository.signup(
        fullName: fullName,
        email: email,
        password: password,
        role: role,
      );

      final session = await _repository.login(email: email, password: password);
      await _tokenStorage.saveSession(
        token: session.accessToken,
        userJson: session.user.toJson(),
      );

      return session.user;
    });
  }

  Future<void> logout() async {
    await _tokenStorage.clear();
    state = const AsyncData(null);
  }
}
