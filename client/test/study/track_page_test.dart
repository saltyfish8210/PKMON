import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:pkmon_app/data/api/api_failure.dart';
import 'package:pkmon_app/data/model/study_models.dart';
import 'package:pkmon_app/features/study/fake_study_api.dart';
import 'package:pkmon_app/features/study/track_page.dart';

class _FixedTrackApi extends FakeStudyApi {
  _FixedTrackApi(this.view, {this.failure});

  final TrackView view;
  final ApiFailure? failure;

  @override
  Future<TrackView> track(String taskId) async {
    if (failure != null) throw failure!;
    return view;
  }
}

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

final TrackView mixedTrack = TrackView(
  taskId: 't1',
  points: <TrackPoint>[
    point(second: 3),
    point(second: 6),
    point(second: 16, valid: false, accuracy: 68, state: 'PAUSED'),
    point(second: 26),
  ],
);

Widget fakeMap(BuildContext context, ValueChanged<LatLng> onTap, List<Marker> markers) {
  return const ColoredBox(key: Key('fake-map'), color: Colors.grey);
}

void main() {
  testWidgets('信息条显示驻留/暂停，拖动时间轴当前位置前进', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: TrackPage(
          api: _FixedTrackApi(mixedTrack),
          taskId: 't1',
          mapBuilder: fakeMap,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 信息条
    expect(find.text('有效驻留'), findsOneWidget);
    expect(find.text('3 秒'), findsOneWidget);
    expect(find.text('1 次'), findsOneWidget);
    expect(find.text('定位精度不足'), findsOneWidget);
    expect(find.text('第 1 / 4 点'), findsOneWidget);

    // 拖到时间轴最右端：当前位置跟着走
    final slider = tester.getRect(find.byKey(const Key('track-slider')));
    await tester.tapAt(Offset(slider.right - 6, slider.center.dy));
    await tester.pumpAndSettle();

    expect(find.text('第 4 / 4 点'), findsOneWidget);
    expect(find.text('第 1 / 4 点'), findsNothing);
  });

  testWidgets('播放回放会自动前进，可暂停', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: TrackPage(
          api: _FixedTrackApi(mixedTrack),
          taskId: 't1',
          mapBuilder: fakeMap,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('播放回放'));
    await tester.pump();
    expect(find.text('暂停回放'), findsOneWidget);
    expect(find.text('第 1 / 4 点'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 750));
    expect(find.text('第 2 / 4 点'), findsOneWidget);

    await tester.tap(find.text('暂停回放'));
    await tester.pumpAndSettle();
    expect(find.text('播放回放'), findsOneWidget);
  });

  testWidgets('快照里的暂停原因枚举显示成中文', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: TrackPage(
          api: _FixedTrackApi(mixedTrack),
          taskId: 't1',
          snapshot: TaskSnapshot(
            taskId: 't1',
            regionId: 'library_entrance',
            status: 'PAUSED',
            effectiveSeconds: 3,
            requiredSeconds: 600,
            serverTime: DateTime.utc(2026, 12, 5, 10, 0, 30),
            pauseReason: 'NO_SIGNAL',
          ),
          mapBuilder: fakeMap,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('定位信号中断'), findsOneWidget);
  });

  testWidgets('空轨迹显示空态', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TrackPage(
          api: _FixedTrackApi(const TrackView(taskId: 't1', points: <TrackPoint>[])),
          taskId: 't1',
          mapBuilder: fakeMap,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('这条任务还没有轨迹点'), findsOneWidget);
  });

  testWidgets('加载失败显示错误态并可重试', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TrackPage(
          api: _FixedTrackApi(
            mixedTrack,
            failure: const ApiFailure(FailureKind.network, '连不上后端服务，请检查网络'),
          ),
          taskId: 't1',
          mapBuilder: fakeMap,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('连不上后端服务，请检查网络'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });
}
