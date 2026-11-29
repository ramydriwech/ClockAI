import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import 'model_update_models.dart';

final modelUpdateRepositoryProvider = Provider<ModelUpdateRepository>((ref) {
  return ModelUpdateRepository(ref.watch(apiClientProvider));
});

final modelUpdateStatusProvider = FutureProvider<ModelUpdateStatus>((ref) async {
  return ref.watch(modelUpdateRepositoryProvider).fetchStatus();
});

class ModelUpdateRepository {
  ModelUpdateRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<ModelUpdateStatus> fetchStatus() async {
    final response = await _apiClient.get('/model-updates/status', authenticated: true);
    return ModelUpdateStatus.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> approve(String requestId) async {
    await _apiClient.post(
      '/model-updates/$requestId/approve',
      authenticated: true,
    );
  }

  Future<void> reject(String requestId) async {
    await _apiClient.post(
      '/model-updates/$requestId/reject',
      authenticated: true,
    );
  }
}
