import 'package:flutter/foundation.dart';

import '../../data/api/api_failure.dart';
import '../../data/api/collection_api.dart';
import '../../data/api/collection_detail_api.dart';
import '../../data/model/collection_models.dart';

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
  CollectionState({required this.api, this.detail});

  final CollectionApi api;

  /// 图鉴 / 背包端口；为空时只加载概览（[dex]、[bag] 保持 null）。
  final CollectionDetailApi? detail;

  CollectionSummary? summary;
  DexView? dex;
  BagView? bag;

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
      if (detailPort == null) {
        final next = await api.summary();
        if (_disposed) return;
        summary = next;
        dex = null;
        bag = null;
      } else {
        final results = await Future.wait<Object>([
          api.summary(),
          detailPort.dex(),
          detailPort.bag(),
        ]);
        if (_disposed) return;
        // 三个接口都成功才整体替换：任何一处失败都保留上一份快照，
        // 这样四个页面不会出现「概览更新了、背包还是旧的」。
        summary = results[0] as CollectionSummary;
        dex = results[1] as DexView;
        bag = results[2] as BagView;
      }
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
