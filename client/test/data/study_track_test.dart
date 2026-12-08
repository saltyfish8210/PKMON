import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/data/api/api_failure.dart';
import 'package:pkmon_app/data/model/study_models.dart';

Map<String, dynamic> _point({
  String t = '2026-12-05T10:00:03Z',
  Object? lat = 39.991863,
  Object? lng = 116.309880,
  Object? accuracy = 12.0,
  Object? valid = true,
  Object? state = 'DWELLING',
}) =>
    <String, dynamic>{
      't': t,
      'lat': lat,
      'lng': lng,
      'accuracy': accuracy,
      'valid': valid,
      'state': state,
    };

void main() {
  test('正常轨迹：解析字段并按时间升序排列', () {
    final view = TrackView.fromJson(<String, dynamic>{
      'taskId': 't1',
      'points': <Object?>[
        _point(t: '2026-12-05T10:00:16Z', accuracy: 15.0),
        _point(t: '2026-12-05T10:00:03Z'),
        _point(
          t: '2026-12-05T10:00:26Z',
          lat: 39.994330,
          lng: 116.308210,
          accuracy: 10.0,
          valid: false,
          state: 'PAUSED',
        ),
      ],
    });

    expect(view.taskId, 't1');
    expect(view.points, hasLength(3));
    expect(view.points[0].sampledAt, DateTime.utc(2026, 12, 5, 10, 0, 3));
    expect(view.points[1].sampledAt, DateTime.utc(2026, 12, 5, 10, 0, 16));
    expect(view.points[2].sampledAt, DateTime.utc(2026, 12, 5, 10, 0, 26));
    expect(view.points[0].valid, isTrue);
    expect(view.points[2].valid, isFalse);
    expect(view.points[2].state, 'PAUSED');
    expect(view.points[1].accuracyMeters, 15.0);
  });

  test('时间乱序：输入倒序也按时间升序输出', () {
    final view = TrackView.fromJson(<String, dynamic>{
      'taskId': 't1',
      'points': <Object?>[
        _point(t: '2026-12-05T10:00:26Z'),
        _point(t: '2026-12-05T10:00:06Z'),
        _point(t: '2026-12-05T10:00:03Z'),
      ],
    });

    expect(
      view.points.map((p) => p.sampledAt).toList(),
      <DateTime>[
        DateTime.utc(2026, 12, 5, 10, 0, 3),
        DateTime.utc(2026, 12, 5, 10, 0, 6),
        DateTime.utc(2026, 12, 5, 10, 0, 26),
      ],
    );
  });

  test('空轨迹是合法数据', () {
    final view = TrackView.fromJson(<String, dynamic>{
      'taskId': 't1',
      'points': <Object?>[],
    });
    expect(view.isEmpty, isTrue);
  });

  test('字段缺失按协议错误处理', () {
    final broken = _point()..remove('valid');
    expect(
      () => TrackView.fromJson(<String, dynamic>{
        'taskId': 't1',
        'points': <Object?>[broken],
      }),
      throwsA(isA<ApiFailure>()),
    );
  });

  test('坐标越界、精度为负、状态未知都拒绝', () {
    for (final bad in <Map<String, dynamic>>[
      _point(lat: 91.0),
      _point(lng: 181.0),
      _point(accuracy: -1.0),
      _point(state: 'FLYING'),
    ]) {
      expect(
        () => TrackView.fromJson(<String, dynamic>{
          'taskId': 't1',
          'points': <Object?>[bad],
        }),
        throwsA(isA<ApiFailure>()),
      );
    }
  });
}
