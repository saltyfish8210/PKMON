import 'package:flutter/foundation.dart';

import '../../data/api/api_failure.dart';
import '../../data/api/collection_api.dart';
import '../../data/api/collection_detail_api.dart';
import '../../data/model/collection_models.dart';
import '../stats/stats_api.dart';
import '../stats/stats_models.dart';

/// 账号收藏的唯一内存副本（12-03 收藏共享状态）。
///
/// 为什么要有它：答对之后，地图收集数、图鉴、背包、统计四处都要变。
/// 如果四个页面各自发请求，就会出现「这页变了、那页还得手动刷新」，
/// 或者四个页面拿到的数字来自不同时刻。所以这里只留一份状态：
///
/// * 外壳在启动时调一次 [refresh]；
/// * 每次捕获成功后**只**调一次 [refresh]；
/// * 四个页面监听同一个对象，自己不请求。
///
/// 数字口径仍以服务端 `/collection/*` 为准，客户端不做本地 +1。
class CollectionState extends ChangeNotifier {
  CollectionState({required this.api, this.detail, this.statsApi});

  /// 统计的三个维度，顺序与统计页的「按周 / 按区域 / 按物种」一致。
  static const List<String> statDimensions = <String>[
    'week',
    'region',
    'species',
  ];

  final CollectionApi api;

  /// 图鉴 / 背包端口；为空时只加载概览（[dex]、[bag] 保持 null）。
  final CollectionDetailApi? detail;

  /// 统计端口；为空时不加载统计（[stats] 保持空表）。
  final StatsApi? statsApi;

  CollectionSummary? summary;
  DexView? dex;
  BagView? bag;

  /// 最近一次成功刷新的统计快照，key 是 week / region / species。
  Map<String, CollectionStats> stats = <String, CollectionStats>{};

  bool _loading = false;
  String? _error;
  Future<void>? _inFlight;
  bool _disposed = false;

  /// 正在请求。页面用它区分「首屏加载」和「已有数据、后台刷新」。
  bool get loading => _loading;

  /// 最近一次刷新的错误消息；成功后清空。非空时页面可以提示重试。
  String? get error => _error;

  /// 是否已经拿到过至少一份概览数据。
  bool get hasData => summary != null;

  /// 某一维度的统计；还没成功加载过时为 null。
  CollectionStats? statsFor(String by) => stats[by];

  /// 拉取概览（以及图鉴/背包，如果构造时给了 [CollectionDetailApi]）。
  ///
  /// 并发调用会合并成同一份请求：正在刷新时再调一次，直接等那一轮，
  /// 不会多打一份——所以「捕获成功后调一次」在任何情况下都只是一次。
  /// 失败时保留上一份数据并写入 [error]，避免四个页面显示不同时刻的数字。
  Future<void> refresh() {
    if (_disposed) return Future<void>.value();
    final running = _inFlight;
    if (running != null) return running;
    final future = _run();
    _inFlight = future;
    return future;
  }

  Future<void> _run() async {
    // 先让出一拍，保证回到调用方之前 [_inFlight] 已经赋值：
    // 监听者在首帧通知里再调 refresh() 时会被合并，而不是又发一轮请求。
    await Future<void>.value();
    try {
      await _loadOnce();
    } finally {
      _inFlight = null;
    }
  }

  Future<void> _loadOnce() async {
    if (_disposed) return;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final detailPort = detail;
      final statsPort = statsApi;
      final futures = <Future<Object>>[api.summary()];
      if (detailPort != null) {
        futures
          ..add(detailPort.dex())
          ..add(detailPort.bag());
      }
      if (statsPort != null) {
        for (final dim in statDimensions) {
          futures.add(statsPort.fetch(dim));
        }
      }
      final results = await Future.wait<Object>(futures);
      if (_disposed) return;
      var index = 0;
      final nextSummary = results[index++] as CollectionSummary;
      DexView? nextDex;
      BagView? nextBag;
      if (detailPort != null) {
        nextDex = results[index++] as DexView;
        nextBag = results[index++] as BagView;
      }
      Map<String, CollectionStats>? nextStats;
      if (statsPort != null) {
        nextStats = <String, CollectionStats>{};
        for (final dim in statDimensions) {
          nextStats[dim] = results[index++] as CollectionStats;
        }
      }
      // 所有接口都成功才整体替换：任何一处失败都保留上一份快照，
      // 这样四个页面（概览/图鉴/背包/统计）不会出现不同时刻的数字。
      summary = nextSummary;
      dex = nextDex;
      bag = nextBag;
      stats = nextStats ?? <String, CollectionStats>{};
    } on ApiFailure catch (failure) {
      if (_disposed) return;
      _error = failure.message;
    } on Exception catch (error) {
      if (_disposed) return;
      _error = '收藏数据加载失败：$error';
    } finally {
      if (!_disposed) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
