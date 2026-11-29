/// Review state of a scan, derived from the backend's `doctor_reviewed` + `status`.
enum ReviewState { awaiting, approved, corrected }

class ScanResult {
  ScanResult({
    required this.scanId,
    required this.imageUrl,
    required this.modelPredictedClass,
    required this.modelConfidence,
    required this.clinicalMeaning,
    required this.clinicalBand,
    required this.shapInterpretation,
    required this.status,
    required this.createdAt,
    this.shapImageUrl,
    this.modelProbabilities,
    this.doctorReviewed = false,
    this.photoNormalized = false,
    this.doctorCorrectClass,
    this.reason,
    this.source,
    this.sharedBy,
  });

  final String scanId;
  final String imageUrl;

  /// CDT score scale shared by the dataset and the model:
  /// 0 = severe impairment ... 5 = cognitively intact.
  final int modelPredictedClass;
  final double modelConfidence;
  final List<double>? modelProbabilities;
  final String clinicalMeaning;
  final String clinicalBand;
  final Object? shapInterpretation;
  final String? shapImageUrl;
  final String status;
  final bool doctorReviewed;
  final bool photoNormalized;
  final int? doctorCorrectClass;
  final String? reason;
  final String? source;
  final String? sharedBy;
  final DateTime createdAt;

  int get score => modelPredictedClass;

  ReviewState get reviewState {
    if (!doctorReviewed) return ReviewState.awaiting;
    return status == 'rejected' ? ReviewState.corrected : ReviewState.approved;
  }

  /// Score to display as "final": the clinician's correction when there is one.
  int get finalScore =>
      reviewState == ReviewState.corrected && doctorCorrectClass != null ? doctorCorrectClass! : modelPredictedClass;

  String get shapSummary {
    final value = shapInterpretation;
    if (value is Map && value['summary'] is String && (value['summary'] as String).isNotEmpty) {
      return value['summary'] as String;
    }
    if (value is String && value.isNotEmpty) return value;
    return 'No explanation available for this scan.';
  }

  /// Where the explanation found most evidence, e.g. "10–11 o'clock".
  String? get focusLabel {
    final value = shapInterpretation;
    if (value is! Map) return null;
    if (value['focus_label'] is String) return value['focus_label'] as String;
    if (value['dominant_region'] is String) return (value['dominant_region'] as String).replaceAll('_', ' ');
    return null;
  }

  /// Share of the attribution that supports the predicted score (0–1), if known.
  double? get supportRatio {
    final value = shapInterpretation;
    return value is Map && value['support_ratio'] is num ? (value['support_ratio'] as num).toDouble() : null;
  }

  ScanResult copyWith({
    String? status,
    bool? doctorReviewed,
    int? doctorCorrectClass,
    String? reason,
  }) {
    return ScanResult(
      scanId: scanId,
      imageUrl: imageUrl,
      modelPredictedClass: modelPredictedClass,
      modelConfidence: modelConfidence,
      modelProbabilities: modelProbabilities,
      clinicalMeaning: clinicalMeaning,
      clinicalBand: clinicalBand,
      shapInterpretation: shapInterpretation,
      shapImageUrl: shapImageUrl,
      status: status ?? this.status,
      doctorReviewed: doctorReviewed ?? this.doctorReviewed,
      photoNormalized: photoNormalized,
      doctorCorrectClass: doctorCorrectClass ?? this.doctorCorrectClass,
      reason: reason ?? this.reason,
      source: source,
      sharedBy: sharedBy,
      createdAt: createdAt,
    );
  }

  factory ScanResult.fromJson(Map<String, dynamic> json) {
    return ScanResult(
      scanId: json['scan_id'] as String,
      imageUrl: json['image_url'] as String? ?? '',
      modelPredictedClass: json['model_predicted_class'] as int? ?? 0,
      modelConfidence: (json['model_confidence'] as num?)?.toDouble() ?? 0,
      modelProbabilities: (json['model_probabilities'] as List<dynamic>?)
          ?.map((value) => (value as num).toDouble())
          .toList(),
      clinicalMeaning: json['clinical_meaning'] as String? ?? '',
      clinicalBand: json['clinical_band'] as String? ?? '',
      shapInterpretation: json['shap_interpretation'],
      shapImageUrl: json['shap_image_url'] as String?,
      status: json['status'] as String? ?? 'approved',
      doctorReviewed: json['doctor_reviewed'] as bool? ?? false,
      photoNormalized: json['photo_normalized'] as bool? ?? false,
      doctorCorrectClass: json['doctor_correct_class'] as int?,
      reason: json['reason'] as String?,
      source: json['source'] as String?,
      sharedBy: json['shared_by'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'scan_id': scanId,
      'image_url': imageUrl,
      'model_predicted_class': modelPredictedClass,
      'model_confidence': modelConfidence,
      'model_probabilities': modelProbabilities,
      'clinical_meaning': clinicalMeaning,
      'clinical_band': clinicalBand,
      'shap_interpretation': shapInterpretation,
      'shap_image_url': shapImageUrl,
      'status': status,
      'doctor_reviewed': doctorReviewed,
      'photo_normalized': photoNormalized,
      'doctor_correct_class': doctorCorrectClass,
      'reason': reason,
      'source': source,
      'shared_by': sharedBy,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

/// Client-side history filters.
enum HistoryFilter { all, awaiting, approved, corrected }

extension HistoryFilterX on HistoryFilter {
  String get label => switch (this) {
    HistoryFilter.all => 'All',
    HistoryFilter.awaiting => 'Awaiting review',
    HistoryFilter.approved => 'Approved',
    HistoryFilter.corrected => 'Corrected',
  };

  bool matches(ScanResult scan) => switch (this) {
    HistoryFilter.all => true,
    HistoryFilter.awaiting => scan.reviewState == ReviewState.awaiting,
    HistoryFilter.approved => scan.reviewState == ReviewState.approved,
    HistoryFilter.corrected => scan.reviewState == ReviewState.corrected,
  };
}
