import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/data/api/api_failure.dart';
import 'package:pkmon_app/data/api/collection_api.dart';
import 'package:pkmon_app/data/api/collection_detail_api.dart';
import 'package:pkmon_app/data/model/collection_models.dart';
import 'package:pkmon_app/features/collection/collection_state.dart';
import 'package:pkmon_app/features/stats/stats_api.dart';
import 'package:pkmon_app/features/stats/stats_models.dart';
import 'package:pkmon_app/features/stats/stats_page.dart';

class _FakeCollection implements CollectionApi {
  int captures = 0;
  bool fail = false;
  int calls = 0;

  @override
  Future<CollectionSummary> summary() async {
    calls += 1;
    if (fail) {
      throw const ApiFailure(FailureKind.network, '连不上后端服务，请检查网络');
    }
    final species = captures >= 2 ? 2 : captures;
    return CollectionSummary(
      collectedSpeciesCount: species,
      totalSpeciesCount: 8,
      captureCount: captures,
    );
  }
}

class _FakeDetail implements CollectionDetailApi {
  int captures = 0;
  bool fail = false;

  @override
  Future<DexView> dex() async {
    if (fail) {
      throw const ApiFailure(FailureKind.network, '连不上后端服务，请检查网络');
    }
    final species = captures >= 2 ? 2 : captures;
    return DexView(
      collectedSpeciesCount: species,
      totalSpeciesCount: 8,
      entries: const <DexEntry>[],
    );
  }

  @override
  Future<BagView> bag() async {
    if (fail) {
      throw const ApiFailure(FailureKind.network, '连不上后端服务，请检查网络');
    }
    return BagView(
      totalCount: captures,
      speciesCount: captures >= 2 ? 2 : captures,
      entries: const <BagEntry>[],
    );
  }
}

class _FakeStats implements StatsApi {
  int captures = 0;
  bool fail = false;
  final List<String> calls = <String>[];

  @override
  Future<CollectionStats> fetch(String by) async {
    calls.add(by);
    if (fail) {
      throw const ApiFailure(FailureKind.network, '连不上后端服务，请检查网络');
    }
    final items = switch (by) {
      'week' => <StatItem>[
        StatItem(key: '2026-W50', label: '第 50 周', count: captures),
      ],
      'region' => <StatItem>[
        StatItem(key: 'library', label: '图书馆', count: captures),
      ],
      'species' => <StatItem>[
        StatItem(key: 'siege_lion', label: '攻城狮', count: captures),
      ],
      _ => <StatItem>[],
    };
    return CollectionStats(by: by, total: captures, items: items);
  }
}

void main() {
  testWidgets('统计页从共享状态取数；捕获后即时 +1，无需手动刷新', (tester) async {
    final api = _FakeCollection();
    final detail = _FakeDetail();
    final stats = _FakeStats();
    final state = CollectionState(api: api, detail: detail, statsApi: stats);
    addTearDown(state.dispose);

    await tester.pumpWidget(MaterialApp(home: StatsPage(state: state)));
    expect(find.text('正在加载统计数据…'), findsOneWidget);

    await state.refresh();
    await tester.pumpAndSettle();
    expect(find.text('还没有收录记录'), findsOneWidget);

    // 模拟捕获成功：CaptureController 走的就是这一次共享状态 refresh。
    api.captures = 1;
    detail.captures = 1;
    stats.captures = 1;
    await state.refresh();
    await tester.pumpAndSettle();

    // 没有点任何刷新按钮，页面直接跟着共享状态变成 1。
    expect(find.text('累计捕获 1 次 · 已收集 1/8 种'), findsOneWidget);
    expect(find.text('第 50 周'), findsOneWidget);
    expect(find.text('1 次'), findsOneWidget);

    await tester.tap(find.text('按区域'));
    await tester.pumpAndSettle();
    expect(find.text('图书馆'), findsOneWidget);

    await tester.tap(find.text('按物种'));
    await tester.pumpAndSettle();
    expect(find.text('攻城狮'), findsOneWidget);

    expect(stats.calls, <String>[
      'week',
      'region',
      'species',
      'week',
      'region',
      'species',
    ]);
  });

  testWidgets('统计加载失败时显示错误，可以点重试恢复', (tester) async {
    final api = _FakeCollection()..fail = true;
    final detail = _FakeDetail()..fail = true;
    final stats = _FakeStats()..fail = true;
    final state = CollectionState(api: api, detail: detail, statsApi: stats);
    addTearDown(state.dispose);

    await tester.pumpWidget(MaterialApp(home: StatsPage(state: state)));
    await state.refresh();
    await tester.pumpAndSettle();

    expect(find.text('连不上后端服务，请检查网络'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    api.fail = false;
    detail.fail = false;
    stats.fail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(find.text('还没有收录记录'), findsOneWidget);
  });
}
