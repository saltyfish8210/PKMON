import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/data/model/study_models.dart';
import 'package:pkmon_app/features/study/track_replay.dart';

TrackPoint point({
  required int second,
  bool valid = true,
  String state = 'DWELLING',
  double accuracy = 12,
}) =>
    TrackPoint(
      sampledAt: DateTime.utc(2026, 12, 5, 10, 0, second),
      latitude: 39.991863,
      longitude: 116.309880,
      accuracyMeters: accuracy,
      valid: valid,
      state: state,
    );

void main() {
  test('分段：两端都有效才是实线段', () {
    final points = <TrackPoint>[
      point(second: 3),
      point(second: 6),
      point(second: 16, valid: false, accuracy: 68),
      point(second: 26),
    ];

    final segments = buildTrackSegments(points);

    expect(segments, hasLength(3));
    expect(segments[0].valid, isTrue);
    expect(segments[1].valid, isFalse);
    expect(segments[2].valid, isFalse);
  });

  test('拖动时间轴：可见轨迹只保留到当前点，线随拖动增长', () {
    final points = <TrackPoint>[
      point(second: 3),
      point(second: 6),
      point(second: 16, valid: false, accuracy: 68),
      point(second: 26),
    ];

    expect(visibleTrackSegments(points, 0), isEmpty);
    expect(visibleTrackSegments(points, 1), hasLength(1));
    final half = visibleTrackSegments(points, 2);
    expect(half, hasLength(2));
    expect(half[1].valid, isFalse);
    expect(visibleTrackSegments(points, 3), hasLength(3));

    // 越界索引夹到合法范围：最后一个点 = 完整轨迹。
    expect(visibleTrackSegments(points, 99), hasLength(3));
    expect(visibleTrackSegments(<TrackPoint>[], 0), isEmpty);
  });

  test('暂停次数：连续 PAUSED 只算一次', () {
    expect(
      trackPauseCount(<TrackPoint>[
        point(second: 3),
        point(second: 6, state: 'PAUSED', valid: false, accuracy: 68),
        point(second: 9, state: 'PAUSED', valid: false, accuracy: 68),
        point(second: 12),
      ]),
      1,
    );
    expect(trackPauseCount(<TrackPoint>[point(second: 3)]), 0);
  });

  test('暂停原因：优先服务端，否则按无效原因推断', () {
    final pausedByAccuracy = <TrackPoint>[
      point(second: 3, state: 'PAUSED', valid: false, accuracy: 68),
    ];
    final pausedOutside = <TrackPoint>[
      point(second: 3, state: 'PAUSED', valid: false, accuracy: 10),
    ];

    expect(trackPauseReason(pausedByAccuracy), '定位精度不足');
    expect(trackPauseReason(pausedOutside), '离开区域');
    expect(
      trackPauseReason(pausedByAccuracy, serverReason: 'NO_SIGNAL'),
      'NO_SIGNAL',
    );
    expect(trackPauseReason(<TrackPoint>[point(second: 3)]), isNull);
  });

  test('有效驻留秒数：只累加相邻有效点，单段上限 30 秒', () {
    final points = <TrackPoint>[
      point(second: 3),
      point(second: 6),
      point(second: 16, valid: false, accuracy: 68),
      point(second: 26),
      point(second: 40),
    ];

    // 3→6 = 3 秒；16→26 之间有点无效，不算；26→40 = 14 秒。
    expect(trackDwellSeconds(points), 17);
  });
}
