import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return TokenStorage();
});

class TokenStorage {
  TokenStorage({FlutterSecureStorage? secureStorage})
    : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _secureStorage;

  static const _tokenKey = 'clockai.jwt';
  static const _userKey = 'clockai.user';

  Future<void> saveSession({
    required String token,
    required Map<String, dynamic> userJson,
  }) async {
    await _secureStorage.write(key: _tokenKey, value: token);
    await _secureStorage.write(key: _userKey, value: jsonEncode(userJson));
  }

  Future<String?> readToken() {
    return _secureStorage.read(key: _tokenKey);
  }

  Future<Map<String, dynamic>?> readUser() async {
    final value = await _secureStorage.read(key: _userKey);
    if (value == null || value.isEmpty) {
      return null;
    }

    return jsonDecode(value) as Map<String, dynamic>;
  }

  Future<void> clear() async {
    await _secureStorage.delete(key: _tokenKey);
    await _secureStorage.delete(key: _userKey);
  }
}
