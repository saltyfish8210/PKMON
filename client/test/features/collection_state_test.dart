import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/data/api/api_failure.dart';
import 'package:pkmon_app/data/api/collection_api.dart';
import 'package:pkmon_app/data/api/collection_detail_api.dart';
import 'package:pkmon_app/data/model/collection_models.dart';
import 'package:pkmon_app/features/collection/collection_state.dart';
import 'package:pkmon_app/features/stats/stats_api.dart';
import 'package:pkmon_app/features/stats/stats_models.dart';

CollectionSummary _summary(int collected, int total, int captures) =>
    CollectionSummary(
      collectedSpeciesCount: collected,
      totalSpeciesCount: total,
      captureCount: captures,
    );

DexView _dex(int collected, int total) => DexView(
  collectedSpeciesCount: collected,
  totalSpeciesCount: total,
  entries: const <DexEntry>[],
);

BagView _bag(int total) => BagView(
  totalCount: total,
  speciesCount: total == 0 ? 0 : 1,
  entries: const <BagEntry>[],
);

class _FakeSummaryApi implements CollectionApi {
  _FakeSummaryApi(this._next);

  CollectionSummary Function() _next;
  int calls = 0;

  set next(CollectionSummary Function() value) => _next = value;

  @override
  Future<CollectionSummary> summary() async {
    calls += 1;
    return _next();
  }
}

class _FakeDetailApi implements CollectionDetailApi {
  _FakeDetailApi({required this.nextDex, required this.nextBag});

  DexView Function() nextDex;
  BagView Function() nextBag;
  int dexCalls = 0;
  int bagCalls = 0;

  @override
  Future<DexView> dex() async {
    dexCalls += 1;
    return nextDex();
  }

  @override
  Future<BagView> bag() async {
    bagCalls += 1;
    return nextBag();
  }
}

class _GatedSummaryApi implements CollectionApi {
  final Completer<CollectionSummary> pending = Completer<CollectionSummary>();
  int calls = 0;

  @override
  Future<CollectionSummary> summary() {
    calls += 1;
    return pending.future;
  }
}

class _FakeStatsApi implements StatsApi {
  _FakeStatsApi(this._next);

  CollectionStats Function(String by) _next;
  final List<String> calls = <String>[];

  set next(CollectionStats Function(String by) value) => _next = value;

  @override
  Future<CollectionStats> fetch(String by) async {
    calls.add(by);
    return _next(by);
  }
}

CollectionStats _stats(String by, int count) => CollectionStats(
  by: by,
  total: count,
  items: <StatItem>[StatItem(key: 'k', label: 'L', count: count)],
);

void main() {
  test('首次 refresh 同时写入概览、图鉴与背包', () async {
    final api = _FakeSummaryApi(() => _summary(0, 8, 0));
    final detail = _FakeDetailApi(
      nextDex: () => _dex(0, 8),
      nextBag: () => _bag(0),
    );
    final state = CollectionState(api: api, detail: detail);
    addTearDown(state.dispose);

    expect(state.hasData, isFalse);
    expect(state.loading, isFalse);

    await state.refresh();

    expect(state.summary!.collectedSpeciesCount, 0);
    expect(state.summary!.totalSpeciesCount, 8);
    expect(state.dex, isNotNull);
    expect(state.bag, isNotNull);
    expect(state.stats, isEmpty);
    expect(state.loading, isFalse);
    expect(state.error, isNull);
    expect(api.calls, 1);
    expect(detail.dexCalls, 1);
    expect(detail.bagCalls, 1);
  });

  test('只给概览端口时，图鉴与背包保持为空', () async {
    final api = _FakeSummaryApi(() => _summary(1, 8, 1));
    final state = CollectionState(api: api);
    addTearDown(state.dispose);

    await state.refresh();

    expect(state.summary!.captureCount, 1);
    expect(state.dex, isNull);
    expect(state.bag, isNull);
  });

  test('并发 refresh 合并成一次请求', () async {
    final api = _GatedSummaryApi();
    final state = CollectionState(api: api);
    addTearDown(state.dispose);

    final first = state.refresh();
    final second = state.refresh();
    expect(identical(first, second), isTrue);

    api.pending.complete(_summary(1, 8, 1));
    await first;
    await second;

    expect(api.calls, 1);
    expect(state.summary!.captureCount, 1);
  });

  test('刷新开始与结束各通知一次', () async {
    final api = _FakeSummaryApi(() => _summary(0, 8, 0));
    final state = CollectionState(api: api);
    addTearDown(state.dispose);

    var notifications = 0;
    state.addListener(() => notifications += 1);

    await state.refresh();

    expect(notifications, 2);
  });

  test('刷新失败保留上一份数据并给出错误，重试成功后清空', () async {
    final api = _FakeSummaryApi(() => _summary(1, 8, 1));
    final state = CollectionState(api: api);
    addTearDown(state.dispose);
    await state.refresh();

    api.next = () =>
        throw const ApiFailure(FailureKind.network, '连不上后端服务，请检查网络');
    await state.refresh();

    expect(state.error, '连不上后端服务，请检查网络');
    expect(state.summary!.captureCount, 1);
    expect(state.hasData, isTrue);
    expect(state.loading, isFalse);

    api.next = () => _summary(2, 8, 2);
    await state.refresh();

    expect(state.error, isNull);
    expect(state.summary!.captureCount, 2);
  });

  test('dispose 之后不再发请求', () async {
    final api = _FakeSummaryApi(() => _summary(0, 8, 0));
    final state = CollectionState(api: api);
    state.dispose();

    await state.refresh();

    expect(api.calls, 0);
  });

  test('给了统计端口时，一次 refresh 同时写入三个维度', () async {
    final api = _FakeSummaryApi(() => _summary(1, 8, 1));
    final detail = _FakeDetailApi(
      nextDex: () => _dex(1, 8),
      nextBag: () => _bag(1),
    );
    final stats = _FakeStatsApi((by) => _stats(by, 1));
    final state = CollectionState(api: api, detail: detail, statsApi: stats);
    addTearDown(state.dispose);

    await state.refresh();

    expect(stats.calls, <String>['week', 'region', 'species']);
    expect(state.stats.keys.toSet(), <String>{'week', 'region', 'species'});
    expect(state.statsFor('week')!.total, 1);
    expect(state.statsFor('region')!.total, 1);
    expect(state.statsFor('species')!.total, 1);
  });

  test('统计接口失败时四处保留上一份完整快照', () async {
    final api = _FakeSummaryApi(() => _summary(1, 8, 1));
    final detail = _FakeDetailApi(
      nextDex: () => _dex(1, 8),
      nextBag: () => _bag(1),
    );
    final stats = _FakeStatsApi((by) => _stats(by, 1));
    final state = CollectionState(api: api, detail: detail, statsApi: stats);
    addTearDown(state.dispose);
    await state.refresh();

    api.next = () => _summary(2, 8, 2);
    stats.next = (by) =>
        throw const ApiFailure(FailureKind.network, '连不上后端服务，请检查网络');
    await state.refresh();

    expect(state.error, '连不上后端服务，请检查网络');
    expect(state.summary!.captureCount, 1);
    expect(state.dex, isNotNull);
    expect(state.bag, isNotNull);
    expect(state.statsFor('week')!.total, 1);
    expect(state.statsFor('species')!.total, 1);
    expect(state.loading, isFalse);

    stats.next = (by) => _stats(by, 2);
    await state.refresh();

    expect(state.error, isNull);
    expect(state.summary!.captureCount, 2);
    expect(state.statsFor('week')!.total, 2);
  });
}
