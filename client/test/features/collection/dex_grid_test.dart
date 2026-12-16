import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/data/api/api_failure.dart';
import 'package:pkmon_app/data/api/collection_api.dart';
import 'package:pkmon_app/data/api/collection_detail_api.dart';
import 'package:pkmon_app/data/model/collection_models.dart';
import 'package:pkmon_app/features/collection/collection_state.dart';
import 'package:pkmon_app/features/collection/collection_tabs.dart';
import 'package:pkmon_app/features/collection/dex_grid.dart';
import 'package:pkmon_app/models/sprite.dart';
import 'package:pkmon_app/widgets/state_views.dart';

class _Catalog implements CollectionApi, CollectionDetailApi {
  bool offline = false;
  int requests = 0;
  int count = 0;
  int total = 8;
  String imageKey = 'siege_lion';

  @override
  Future<CollectionSummary> summary() async => CollectionSummary(
    collectedSpeciesCount: count > 0 ? 1 : 0,
    totalSpeciesCount: total,
    captureCount: count,
  );

  @override
  Future<DexView> dex() async {
    requests++;
    if (offline) throw const ApiFailure(FailureKind.network, '网络不可用');
    return DexView(
      collectedSpeciesCount: count > 0 ? 1 : 0,
      totalSpeciesCount: total,
      entries: [
        for (var i = 1; i <= total; i++)
          DexEntry(
            speciesId: 'species_$i',
            name: i == 2 ? '攻城狮' : '隐藏精灵$i',
            catalogNumber: i,
            count: i == 2 ? count : 0,
            imageKey: imageKey,
            description: '介绍$i',
          ),
      ],
    );
  }

  @override
  Future<BagView> bag() async => BagView(
    totalCount: count,
    speciesCount: count > 0 ? 1 : 0,
    entries: [
      if (count > 0)
        BagEntry(speciesId: 'species_2', name: '攻城狮', count: count),
    ],
  );
}

Future<CollectionState> _open(WidgetTester tester, _Catalog api) async {
  final state = CollectionState(api: api, detail: api);
  addTearDown(state.dispose);
  await state.refresh();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: DexTab(state: state)),
    ),
  );
  return state;
}

void main() {
  testWidgets('四档宽度均展示八格，窄屏四列，未解锁不加载立绘或透露名称', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final api = _Catalog();
    await _open(tester, api);
    for (final width in [412.0, 600.0, 900.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpAndSettle();
      expect(find.text('图鉴 0 / 8'), findsOneWidget);
      expect(find.byIcon(Icons.question_mark_rounded), findsNWidgets(8));
      expect(find.text('未解锁'), findsNWidgets(8));
      expect(find.text('攻城狮'), findsNothing);
      expect(find.byType(Image), findsNothing);
      final first = tester.getCenter(find.text('No.001'));
      final fourth = tester.getCenter(find.text('No.004'));
      final fifth = tester.getCenter(find.text('No.005'));
      expect(fourth.dy, first.dy);
      if (width < 900) {
        expect(fifth.dx, first.dx);
        expect(fifth.dy, greaterThan(first.dy));
      } else {
        expect(tester.getCenter(find.text('No.008')).dy, first.dy);
      }
      expect(tester.takeException(), isNull);
    }
    expect(api.requests, 1);
  });

  for (final key in ['siege_lion', AppAssets.siegeLion]) {
    testWidgets('共享刷新只点亮已收录项，次数与种类分开，兼容 $key', (tester) async {
      final api = _Catalog()..imageKey = key;
      final state = await _open(tester, api);
      api.count = 3;
      await state.refresh();
      await tester.pumpAndSettle();
      expect(find.text('图鉴 1 / 8'), findsOneWidget);
      expect(find.text('×3'), findsOneWidget);
      expect(find.text('介绍2'), findsOneWidget);
      expect(find.text('介绍1'), findsNothing);
      expect(find.byIcon(Icons.question_mark_rounded), findsNWidgets(7));
      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as AssetImage).assetName, AppAssets.siegeLion);
      expect(api.requests, 2);
    });
  }

  testWidgets('后台刷新失败保留快照，重试成功后恢复且总数取自概览', (tester) async {
    final api = _Catalog()
      ..count = 1
      ..imageKey = '';
    final state = await _open(tester, api);
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, AppAssets.spiritPlaceholder);
    api.offline = true;
    await state.refresh();
    await tester.pumpAndSettle();
    expect(find.text('图鉴 1 / 8'), findsOneWidget);
    expect(find.text('网络不可用'), findsOneWidget);
    api
      ..offline = false
      ..count = 0;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('网络不可用'), findsNothing);
    expect(find.text('图鉴 0 / 8'), findsOneWidget);
    expect(find.byIcon(Icons.question_mark_rounded), findsNWidgets(8));
    expect(api.requests, 3);
  });

  testWidgets('空目录刷新失败时只显示错误，重试成功后恢复空态', (tester) async {
    final api = _Catalog()..total = 0;
    final state = await _open(tester, api);
    expect(find.text('图鉴还没有内容'), findsOneWidget);

    api.offline = true;
    await state.refresh();
    await tester.pumpAndSettle();
    expect(find.byType(StateView), findsOneWidget);
    expect(find.text('网络不可用'), findsOneWidget);
    expect(find.text('图鉴还没有内容'), findsNothing);
    expect(find.byType(DexGrid), findsNothing);

    api.offline = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('网络不可用'), findsNothing);
    expect(find.text('图鉴还没有内容'), findsOneWidget);
    expect(api.requests, 3);
  });

  testWidgets('首次读取失败后通过统一三态重试，空目录不造格子', (tester) async {
    final api = _Catalog()..offline = true;
    await _open(tester, api);
    expect(find.byType(StateView), findsOneWidget);
    expect(find.text('网络不可用'), findsOneWidget);
    api
      ..offline = false
      ..total = 0;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.byType(StateView), findsOneWidget);
    expect(find.text('图鉴还没有内容'), findsOneWidget);
    expect(find.byType(DexGrid), findsNothing);
    expect(api.requests, 2);
  });
}
