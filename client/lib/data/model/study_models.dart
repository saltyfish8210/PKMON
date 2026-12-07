import '../api/api_failure.dart';
import 'parsing.dart';

const _taskStatuses = <String>{
  'WAITING',
  'DWELLING',
  'PAUSED',
  'TRIGGERED',
  'ENDED',
};

/// 自习任务快照。状态只能由服务端返回，客户端不得本地改为 TRIGGERED。
class TaskSnapshot {
  const TaskSnapshot({
    required this.taskId,
    required this.regionId,
    required this.status,
    required this.effectiveSeconds,
    required this.requiredSeconds,
    required this.serverTime,
    this.locationSource,
    this.pauseReason,
    this.spawnId,
    this.sampleAccepted,
    this.rejectionReason,
  });

  factory TaskSnapshot.fromJson(Map<String, dynamic> json) {
    final status = requireString(json, 'status');
    if (!_taskStatuses.contains(status)) {
      throw ApiFailure.protocol('未知任务状态 $status');
    }
    return TaskSnapshot(
      taskId: requireString(json, 'taskId'),
      regionId: requireString(json, 'regionId'),
      status: status,
      locationSource: optionalString(json, 'locationSource'),
      pauseReason: optionalString(json, 'pauseReason'),
      effectiveSeconds: requireInt(json, 'effectiveSeconds'),
      requiredSeconds: requireInt(json, 'requiredSeconds'),
      spawnId: optionalString(json, 'spawnId'),
      serverTime: requireUtcTime(json, 'serverTime'),
      sampleAccepted: optionalBool(json, 'sampleAccepted'),
      rejectionReason: optionalString(json, 'rejectionReason'),
    );
  }

  /// `GET /study/tasks/current` 的 data.task 可为 null。
  static TaskSnapshot? fromCurrentEnvelope(Map<String, dynamic> data) {
    final task = data['task'];
    if (task == null) return null;
    return TaskSnapshot.fromJson(asJsonMap(task, 'task'));
  }

  final String taskId;
  final String regionId;
  final String status;
  final String? locationSource;
  final String? pauseReason;
  final int effectiveSeconds;
  final int requiredSeconds;
  final String? spawnId;
  final DateTime serverTime;
  final bool? sampleAccepted;
  final String? rejectionReason;
}

/// 上传给服务端的位置样本（只含上传字段，不含本地定位实现）。
class LocationSampleDto {  const LocationSampleDto({
    required this.sampleId,
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.sampledAt,
    required this.coordinateSystem,
    required this.source,
  });

  final String sampleId;
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final DateTime sampledAt;
  final String coordinateSystem;
  final String source;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sampleId': sampleId,
        'latitude': latitude,
        'longitude': longitude,
        'accuracyMeters': accuracyMeters,
        'sampledAt': sampledAt.toUtc().toIso8601String(),
        'coordinateSystem': coordinateSystem,
        'source': source,
      };
}

/// 轨迹点：`GET /study/tasks/{id}/track` 的一个采样。
///
/// [valid] 是服务端算好的口径（精度 ≤ 50 米且落在区域内）；
/// [state] 是该样本被判定时的任务状态（DWELLING / PAUSED / …），
/// 回放页据此统计暂停次数与暂停原因。
class TrackPoint {
  const TrackPoint({
    required this.sampledAt,
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.valid,
    required this.state,
  });

  factory TrackPoint.fromJson(Map<String, dynamic> json) {
    final latitude = requireDouble(json, 'lat');
    final longitude = requireDouble(json, 'lng');
    final accuracy = requireDouble(json, 'accuracy');
    if (latitude.abs() > 90 || longitude.abs() > 180) {
      throw ApiFailure.protocol('轨迹点坐标超出范围');
    }
    if (!accuracy.isFinite || accuracy < 0) {
      throw ApiFailure.protocol('轨迹点精度非法');
    }
    final state = requireString(json, 'state');
    if (!_taskStatuses.contains(state)) {
      throw ApiFailure.protocol('轨迹点状态未知 $state');
    }
    return TrackPoint(
      sampledAt: requireUtcTime(json, 't'),
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: accuracy,
      valid: requireBool(json, 'valid'),
      state: state,
    );
  }

  final DateTime sampledAt;
  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final bool valid;
  final String state;
}

/// 一次任务的完整轨迹。服务端按时间升序返回；客户端仍按时间排序一次，
/// 避免上游偶发乱序让回放时间轴倒退。
class TrackView {
  const TrackView({required this.taskId, required this.points});

  factory TrackView.fromJson(Map<String, dynamic> json) {
    final raw = asJsonList(json['points'], 'points');
    final points = raw
        .map((item) => TrackPoint.fromJson(asJsonMap(item, 'points[]')))
        .toList()
      ..sort((a, b) => a.sampledAt.compareTo(b.sampledAt));
    return TrackView(
      taskId: requireString(json, 'taskId'),
      points: List<TrackPoint>.unmodifiable(points),
    );
  }

  final String taskId;
  final List<TrackPoint> points;

  bool get isEmpty => points.isEmpty;
}
