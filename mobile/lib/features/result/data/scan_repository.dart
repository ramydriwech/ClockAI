import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client.dart';
import 'scan_models.dart';

final scanRepositoryProvider = Provider<ScanRepository>((ref) {
  return ScanRepository(ref.watch(apiClientProvider));
});

/// The signed-in user's scans (newest first). Invalidate after an upload or a review.
final historyProvider = FutureProvider<List<ScanResult>>((ref) {
  return ref.watch(scanRepositoryProvider).fetchHistory();
});

/// Scans shared to the doctors' team database.
final sharedScansProvider = FutureProvider<List<ScanResult>>((ref) {
  return ref.watch(scanRepositoryProvider).fetchSharedScans();
});

class ScanRepository {
  ScanRepository(this._apiClient);

  final ApiClient _apiClient;

  static const _historyCacheKey = 'clockai.history.cache';
  static const _detailCachePrefix = 'clockai.scan.detail.';

  Future<ScanResult> uploadScan(Uint8List imageBytes, String fileName) async {
    final compressedBytes = await _compressImage(imageBytes);

    final form = FormData.fromMap({
      'image_file': MultipartFile.fromBytes(
        compressedBytes,
        filename: fileName,
        contentType: DioMediaType('image', 'jpeg'),
      ),
    });

    final response = await _apiClient.post(
      '/scan/upload',
      data: form,
      authenticated: true,
    );

    final result = ScanResult.fromJson(response.data as Map<String, dynamic>);
    await _cacheScanDetail(result);
    return result;
  }

  Future<void> submitFeedback({
    required String scanId,
    required String status,
    int? doctorCorrectClass,
    String? reason,
  }) async {
    await _apiClient.post(
      '/scan/$scanId/feedback',
      authenticated: true,
      data: {
        'status': status,
        'doctor_correct_class': doctorCorrectClass,
        'reason': reason,
      },
    );
  }

  Future<void> submitCorrection({
    required String scanId,
    required int doctorCorrectClass,
    String? reason,
  }) async {
    await _apiClient.post(
      '/scan/$scanId/correction',
      authenticated: true,
      data: {
        'doctor_correct_class': doctorCorrectClass,
        'reason': reason,
      },
    );
  }

  Future<void> shareScan(String scanId) async {
    await _apiClient.post(
      '/doctors-db/share',
      authenticated: true,
      data: {'scan_id': scanId},
    );
  }

  Future<List<ScanResult>> fetchSharedScans() async {
    final response = await _apiClient.get('/doctors-db', authenticated: true);
    final rawList = response.data as List<dynamic>;
    return rawList
        .map((item) => ScanResult.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<ScanResult>> fetchHistory({String? statusFilter}) async {
    try {
      final response = await _apiClient.get(
        '/history',
        queryParameters: statusFilter == null ? null : {'status_filter': statusFilter},
        authenticated: true,
      );

      final rawList = response.data as List<dynamic>;
      final history = rawList
          .map((item) => ScanResult.fromJson(item as Map<String, dynamic>))
          .toList();

      await _cacheHistory(history);
      return history;
    } catch (_) {
      final cached = await _readCachedHistory();
      if (statusFilter == null) {
        return cached;
      }

      return cached.where((item) => item.status == statusFilter).toList();
    }
  }

  Future<ScanResult> fetchScanDetail(String scanId) async {
    try {
      final response = await _apiClient.get('/scan/$scanId', authenticated: true);
      final result = ScanResult.fromJson(response.data as Map<String, dynamic>);
      await _cacheScanDetail(result);
      return result;
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString('$_detailCachePrefix$scanId');
      if (cached == null) {
        rethrow;
      }
      return ScanResult.fromJson(jsonDecode(cached) as Map<String, dynamic>);
    }
  }

  /// Shrinks phone photos before upload (mobile only; the backend also resizes).
  Future<Uint8List> _compressImage(Uint8List bytes) async {
    if (kIsWeb) {
      return bytes;
    }
    try {
      final compressed = await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: 1600,
        minHeight: 1600,
        quality: 88,
        format: CompressFormat.jpeg,
      );
      return compressed.isEmpty ? bytes : compressed;
    } catch (_) {
      return bytes;
    }
  }

  Future<void> _cacheHistory(List<ScanResult> history) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = history.map((item) => item.toJson()).toList();
    await prefs.setString(_historyCacheKey, jsonEncode(encoded));
  }

  Future<List<ScanResult>> _readCachedHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_historyCacheKey);
    if (value == null || value.isEmpty) {
      return <ScanResult>[];
    }

    final decoded = jsonDecode(value) as List<dynamic>;
    return decoded
        .map((item) => ScanResult.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> _cacheScanDetail(ScanResult result) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_detailCachePrefix${result.scanId}',
      jsonEncode(result.toJson()),
    );
  }
}
