import '../../data/model/study_models.dart';

/// 相邻两点构成的一段轨迹。
///
/// 手册 4-2 的绘制规则：只有**两端都有效**才画实线；
/// 任一端无效（精度 > 50 米或落在区域外）这一段画浅色虚线。
class TrackSegment {
  const TrackSegment({required this.from, required this.to});

  final TrackPoint from;
  final TrackPoint to;

  bool get valid => from.valid && to.valid;
}

List<TrackSegment> buildTrackSegments(List<TrackPoint> points) {
  return <TrackSegment>[
    for (var i = 0; i + 1 < points.length; i++)
      TrackSegment(from: points[i], to: points[i + 1]),
  ];
}

/// 拖动时间轴时地图上可见的轨迹段：只保留到当前点为止（线随拖动增长）。
///
/// [index] 是当前选中的点索引；首帧 index=0 时还没有线段，拖到最后一个
/// 点（或播放到末尾）时返回完整轨迹。越界索引会被夹到合法范围。
List<TrackSegment> visibleTrackSegments(List<TrackPoint> points, int index) {
  if (points.isEmpty) return const <TrackSegment>[];
  final last = index.clamp(0, points.length - 1);
  return buildTrackSegments(points.sublist(0, last + 1));
}

/// 暂停次数：进入 `PAUSED` 的次数；连续多个 PAUSED 只算一次。
int trackPauseCount(List<TrackPoint> points) {
  var count = 0;
  String? previous;
  for (final point in points) {
    if (point.state == 'PAUSED' && previous != 'PAUSED') count += 1;
    previous = point.state;
  }
  return count;
}

/// 暂停原因。
///
/// 服务端轨迹只给状态、不给原因文本，所以：
///   1. 任务快照里有 `pauseReason` 时优先用它（服务端权威）；
///   2. 否则从暂停点自身推断——精度 > 50 米是“定位精度不足”，
///      精度没问题却无效就是“离开区域”。
String? trackPauseReason(List<TrackPoint> points, {String? serverReason}) {
  if (serverReason != null && serverReason.isNotEmpty) return serverReason;
  final reasons = <String>[];
  for (final point in points) {
    if (point.state != 'PAUSED' || point.valid) continue;
    final reason = point.accuracyMeters > 50 ? '定位精度不足' : '离开区域';
    if (!reasons.contains(reason)) reasons.add(reason);
  }
  return reasons.isEmpty ? null : reasons.join(' · ');
}

/// 从轨迹推算的有效驻留秒数：相邻两个有效点的时间差累加。
///
/// 单段最多算 30 秒，对应服务端“样本年龄不超过 30 秒”的规则；
/// 任务快照带 `effectiveSeconds` 时以快照为准，这里只作兜底。
int trackDwellSeconds(List<TrackPoint> points) {
  var total = 0;
  for (var i = 1; i < points.length; i++) {
    if (!points[i].valid || !points[i - 1].valid) continue;
    final gap = points[i].sampledAt.difference(points[i - 1].sampledAt).inSeconds;
    if (gap > 0 && gap <= 30) total += gap;
  }
  return total;
}
