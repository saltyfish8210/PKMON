import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/data/api/collection_api.dart';
import 'package:pkmon_app/data/api/collection_detail_api.dart';
import 'package:pkmon_app/data/model/collection_models.dart';
import 'package:pkmon_app/features/collection/collection_page.dart';
import 'package:pkmon_app/features/collection/collection_state.dart';
import 'package:pkmon_app/features/collection/collection_tabs.dart';
import 'package:pkmon_app/widgets/state_views.dart';

/// 永不返回，用来把页面停在加载态。
class _NeverCollectionApi implements CollectionApi {
  @override
  Future<CollectionSummary> summary() => Completer<CollectionSummary>().future;
}

class _NeverDetailApi implements CollectionDetailApi {
  @override
  Future<DexView> dex() => Completer<DexView>().future;

  @override
  Future<BagView> bag() => Completer<BagView>().future;
}

CollectionState _loadingState() {
  final state = CollectionState(
    api: _NeverCollectionApi(),
    detail: _NeverDetailApi(),
  );
  unawaited(state.refresh());
  return state;
}

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('图鉴页签用 StateView 显示加载态', (tester) async {
    final state = _loadingState();
    addTearDown(state.dispose);
    await tester.pumpWidget(_wrap(DexTab(state: state)));
    await tester.pump();

    expect(find.byType(StateView), findsOneWidget);
    expect(find.text('正在读取图鉴…'), findsOneWidget);
  });

  testWidgets('背包页签用 StateView 显示加载态', (tester) async {
    final state = _loadingState();
    addTearDown(state.dispose);
    await tester.pumpWidget(_wrap(BagTab(state: state)));
    await tester.pump();

    expect(find.byType(StateView), findsOneWidget);
    expect(find.text('正在读取背包…'), findsOneWidget);
  });

  testWidgets('收藏页用 StateView 显示加载态', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CollectionPage(
          api: _NeverCollectionApi(),
          detail: _NeverDetailApi(),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(StateView), findsOneWidget);
    expect(find.text('正在读取收藏…'), findsOneWidget);
  });
}
