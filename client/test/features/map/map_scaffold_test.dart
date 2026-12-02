import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:pkmon_app/features/map/map_scaffold.dart';

void main() {
  testWidgets('点地图拿到经纬度，并画出「我在这里」标记', (tester) async {
    LatLng? picked;
    List<Marker>? lastMarkers;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapScaffold(
            onPickLocation: (double lat, double lng) {
              picked = LatLng(lat, lng);
            },
            mapBuilder: (
              BuildContext context,
              ValueChanged<LatLng> onTap,
              List<Marker> markers,
            ) {
              lastMarkers = markers;
              return GestureDetector(
                key: const Key('map-stub'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(const LatLng(39.99, 116.31)),
                child: const ColoredBox(color: Colors.green),
              );
            },
          ),
        ),
      ),
    );

    expect(lastMarkers, isNotNull);
    expect(
      lastMarkers!.any((Marker m) => m.point.latitude == 39.99),
      isFalse,
      reason: '未点选前不应有「我在这里」标记',
    );

    await tester.tap(find.byKey(const Key('map-stub')));
    await tester.pump();

    expect(picked, isNotNull);
    expect(picked!.latitude, closeTo(39.99, 1e-9));
    expect(picked!.longitude, closeTo(116.31, 1e-9));
    expect(
      lastMarkers!.any(
        (Marker m) => m.point.latitude == 39.99 && m.point.longitude == 116.31,
      ),
      isTrue,
      reason: '点选后应把「我在这里」标记传给地图',
    );
  });

  testWidgets('info 可以传 ListView，抽屉里正常滚动不报无界高度', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapScaffold(
            mapBuilder: (
              BuildContext context,
              ValueChanged<LatLng> onTap,
              List<Marker> markers,
            ) =>
                const ColoredBox(color: Colors.green),
            info: ListView(
              children: List<Widget>.generate(
                30,
                (int i) => Text('附近精灵 $i'),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('附近精灵 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('四个地图控件热区 >=44，图层按钮可切换', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapScaffold(
            mapBuilder: (
              BuildContext context,
              ValueChanged<LatLng> onTap,
              List<Marker> markers,
            ) =>
                const ColoredBox(color: Colors.green),
          ),
        ),
      ),
    );

    for (final String key in <String>[
      'map-control-layer',
      'map-control-zoom-in',
      'map-control-zoom-out',
      'map-control-recenter',
    ]) {
      final Finder finder = find.byKey(Key(key));
      expect(finder, findsOneWidget, reason: key);
      final Size size = tester.getSize(finder);
      expect(size.width, greaterThanOrEqualTo(44), reason: '$key 宽度');
      expect(size.height, greaterThanOrEqualTo(44), reason: '$key 高度');
    }

    expect(find.byTooltip('切换卫星图'), findsOneWidget);
    await tester.tap(find.byKey(const Key('map-control-layer')));
    await tester.pump();
    expect(find.byTooltip('切换矢量图'), findsOneWidget);
  });
}
