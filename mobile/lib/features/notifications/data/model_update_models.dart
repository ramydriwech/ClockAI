class ModelUpdateStatus {
  ModelUpdateStatus({
    required this.status,
    this.requestId,
    this.pendingCount,
    this.createdAt,
    this.approvedAt,
    this.completedAt,
  });

  final String status;
  final String? requestId;
  final int? pendingCount;
  final DateTime? createdAt;
  final DateTime? approvedAt;
  final DateTime? completedAt;

  bool get isNone => status == 'none';
  bool get isPending => status == 'pending';
  bool get isRunning => status == 'running';
  bool get isApproved => status == 'approved';
  bool get isCompleted => status == 'completed';
  bool get isRejected => status == 'rejected';

  factory ModelUpdateStatus.fromJson(Map<String, dynamic> json) {
    return ModelUpdateStatus(
      status: json['status'] as String? ?? 'none',
      requestId: json['request_id'] as String?,
      pendingCount: json['pending_count'] as int?,
      createdAt: _parseDate(json['created_at']),
      approvedAt: _parseDate(json['approved_at']),
      completedAt: _parseDate(json['completed_at']),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
