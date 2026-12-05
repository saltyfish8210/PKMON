import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:pkmon_app/features/map/nearby_spirits.dart';
import 'package:pkmon_app/features/map/spirit_card.dart';
import 'package:pkmon_app/features/map/spirit_marker.dart';

NearbySpirit spirit() => const NearbySpirit(
  spawnId: 'spawn-1',
  speciesId: 'study_spirit',
  name: '自习精灵',
  iconKey: 'spirit_placeholder',
  distanceMeters: 12,
  regionName: '图书馆',
  position: LatLng(39.991863, 116.30988),
);

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('精灵标记是 48×48 立绘 + 底部尖角，点击回调', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      wrap(
        Center(
          child: SpiritMarker(spirit: spirit(), onTap: () => tapped++),
        ),
      ),
    );

    final Size size = tester.getSize(find.byType(SpiritMarker));
    expect(size.width, 48);
    expect(size.height, 54, reason: '48 立绘 + 6 像素尖角');

    await tester.tap(find.byType(SpiritMarker));
    expect(tapped, 1);
  });

  testWidgets('卡片显示编号、名字、地点、距离和「遇见」', (tester) async {
    var encountered = 0;
    var closed = 0;
    await tester.pumpWidget(
      wrap(
        SpiritCard(
          spirit: spirit(),
          catalogNumber: 2,
          onEncounter: () => encountered++,
          onClose: () => closed++,
        ),
      ),
    );

    expect(find.text('No.002'), findsOneWidget);
    expect(find.text('自习精灵'), findsOneWidget);
    expect(find.text('图书馆'), findsOneWidget);
    expect(find.text('距你 12 米'), findsOneWidget);

    await tester.tap(find.byKey(const Key('spirit-card-encounter')));
    expect(encountered, 1);

    await tester.tap(find.byKey(const Key('spirit-card-close')));
    expect(closed, 1);
  });

  testWidgets('还没有图鉴编号时退回显示物种 ID', (tester) async {
    await tester.pumpWidget(
      wrap(SpiritCard(spirit: spirit(), onEncounter: () {})),
    );

    expect(find.text('study_spirit'), findsOneWidget);
    expect(find.byKey(const Key('spirit-card-close')), findsNothing);
  });
}
