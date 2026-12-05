import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:pkmon_app/data/api/api_client.dart';
import 'package:pkmon_app/data/api/collection_api.dart';
import 'package:pkmon_app/data/model/collection_models.dart';
import 'package:pkmon_app/features/capture/capture_page.dart';
import 'package:pkmon_app/features/collection/collection_state.dart';
import 'package:pkmon_app/features/map/map_home_page.dart';
import 'package:pkmon_app/features/map/map_scaffold.dart';

import '../../data/test_support.dart';

class _FakeCollectionApi implements CollectionApi {
  @override
  Future<CollectionSummary> summary() async => const CollectionSummary(
    collectedSpeciesCount: 1,
    totalSpeciesCount: 8,
    captureCount: 1,
  );
}

/// 暴露一个「图鉴晚到」的入口，验证地图页会跟着共享状态补编号。
class _TestCollectionState extends CollectionState {
  _TestCollectionState() : super(api: _FakeCollectionApi());

  void publishDex(DexView value) {
    dex = value;
    notifyListeners();
  }
}

const DexView _dexWithStudySpirit = DexView(
  collectedSpeciesCount: 1,
  totalSpeciesCount: 8,
  entries: <DexEntry>[
    DexEntry(
      speciesId: 'study_spirit',
      name: '自习精灵',
      count: 1,
      catalogNumber: 2,
    ),
  ],
);

const Map<String, dynamic> _nearbyItem = <String, dynamic>{
  'spawnId': 'spawn-1',
  'speciesId': 'study_spirit',
  'name': '自习精灵',
  'iconKey': 'spirit_placeholder',
  'distanceMeters': 12,
  'regionName': '图书馆',
  'latitude': 39.991863,
  'longitude': 116.30988,
};

Widget _mapStub(
  BuildContext context,
  ValueChanged<LatLng> onTap,
  List<Marker> markers,
) {
  return Stack(
    children: <Widget>[
      Positioned.fill(
        child: GestureDetector(
          key: const Key('map-stub'),
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(const LatLng(39.9955, 116.31)),
          child: const ColoredBox(color: Colors.green),
        ),
      ),
      for (var i = 0; i < markers.length; i++)
        Positioned(left: 20, top: 20 + i * 80.0, child: markers[i].child),
    ],
  );
}

void main() {
  testWidgets('点精灵标记弹出卡片；进答题页返回后地图状态不丢', (tester) async {
    final challengeData =
        fixture('07-challenge.json')['data'] as Map<String, dynamic>;
    var nearbyRequests = 0;
    var collectionRequests = 0;
    List<Marker>? markersSeen;

    final ApiClient client = clientWith(
      MockClient((request) async {
        final String path = request.url.path;
        if (path.contains('/collection/')) collectionRequests++;
        if (request.method == 'GET' && path.endsWith('/capture/nearby')) {
          nearbyRequests++;
          return envelope(<String, dynamic>{
            'items': <Map<String, dynamic>>[_nearbyItem],
          });
        }
        if (request.method == 'POST' && path.endsWith('/capture/challenge')) {
          return envelope(<String, dynamic>{
            ...challengeData,
            'spawnId': 'spawn-1',
          });
        }
        return envelope(<String, dynamic>{});
      }),
    );

    final collectionState = _TestCollectionState();
    addTearDown(collectionState.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: MapHomePage(
          client: client,
          collectionState: collectionState,
          mapBuilder:
              (
                BuildContext context,
                ValueChanged<LatLng> onTap,
                List<Marker> markers,
              ) {
                markersSeen = markers;
                return _mapStub(context, onTap, markers);
              },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // MapScaffold 的 State 持有内部 MapViewController（中心/缩放），
    // 进答题页再返回后必须是同一个实例，地图相机才不会被重置。
    final State<MapScaffold> mapState = tester.state<State<MapScaffold>>(
      find.byType(MapScaffold),
    );

    expect(find.byKey(const Key('spirit-marker-spawn-1')), findsOneWidget);
    expect(find.byKey(const Key('spirit-card')), findsNothing);
    expect(nearbyRequests, 1);

    // 标记几何：48×48 立绘 + 6 像素尖角，顶部对齐让尖角落在坐标点。
    final Marker spiritMarker = markersSeen!.first;
    expect(spiritMarker.width, 48);
    expect(spiritMarker.height, 54);
    expect(spiritMarker.alignment, Alignment.topCenter);

    // 点标记只弹卡片，不直接进答题页。
    await tester.tap(find.byKey(const Key('spirit-marker-spawn-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('spirit-card')), findsOneWidget);
    expect(find.text('自习精灵'), findsWidgets);
    expect(find.text('距你 12 米'), findsOneWidget);
    // 图鉴还没到：编号先退回物种 ID。
    expect(find.text('study_spirit'), findsOneWidget);

    // 图鉴晚到后，卡片订阅共享状态，自己补上编号。
    collectionState.publishDex(_dexWithStudySpirit);
    await tester.pumpAndSettle();
    expect(find.text('No.002'), findsOneWidget);
    expect(find.text('study_spirit'), findsNothing);

    // 先在地图上点一个位置，验证返回后「我在这里」还在。
    await tester.tap(find.byKey(const Key('map-stub')));
    await tester.pumpAndSettle();
    expect(find.textContaining('我在这里：39.99550, 116.31000'), findsOneWidget);
    final int afterPickRequests = nearbyRequests;

    // 重新选中精灵，点「遇见」进答题页。
    await tester.tap(find.byKey(const Key('spirit-marker-spawn-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('spirit-card-encounter')));
    await tester.pumpAndSettle();

    expect(find.byType(CapturePage), findsOneWidget);
    expect(find.text('一次新的相遇'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // 返回后卡片收起、附近列表补刷一次；地图相机与「我在这里」仍是原来的。
    expect(
      tester.state<State<MapScaffold>>(find.byType(MapScaffold)),
      same(mapState),
      reason: 'MapScaffold 不应被重建，内部 MapViewController 的中心/缩放要保留',
    );
    expect(find.byKey(const Key('spirit-card')), findsNothing);
    expect(find.byKey(const Key('spirit-marker-spawn-1')), findsOneWidget);
    expect(find.textContaining('我在这里：39.99550, 116.31000'), findsOneWidget);
    expect(nearbyRequests, afterPickRequests + 1);
    // 地图页不自己发收藏请求；收藏数字由 CaptureController 刷新共享状态。
    expect(collectionRequests, 0);
  });

  testWidgets('面板滚下去后点标记，卡片会回到可见位置', (tester) async {
    final items = List<Map<String, dynamic>>.generate(
      8,
      (i) => <String, dynamic>{
        ..._nearbyItem,
        'spawnId': 'spawn-$i',
        'name': '精灵$i',
      },
    );
    final ApiClient client = clientWith(
      MockClient(
        (request) async => envelope(<String, dynamic>{'items': items}),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MapHomePage(client: client, mapBuilder: _mapStub),
      ),
    );
    await tester.pumpAndSettle();

    final Finder panelList = find.byType(ListView);
    expect(panelList, findsOneWidget);
    await tester.drag(panelList, const Offset(0, -300));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('spirit-marker-spawn-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('spirit-card')), findsOneWidget);
    expect(
      find.byKey(const Key('spirit-card-encounter')).hitTestable(),
      findsOneWidget,
      reason: '卡片应滚回面板顶部，按钮可见可点',
    );
  });
}
