import 'dart:async';

import 'location_sample.dart';

/// 位置采集端口（design：LocationProviderPort）。
///
/// 上层（StudyController / 地图）只依赖本接口：
/// - [start] 开始采样；权限或服务不可用时抛异常或发错误，由调用方提示；
/// - [stop] 停止采样，可重复调用；
/// - [samples] 只推送通过精度过滤的样本；
/// - [errors] 推送权限、服务、断流恢复等错误。
///
/// 旧课堂 Demo 的字符串地点接口在 `core/location_provider.dart`，两者并行。
abstract interface class LocationProviderPort {
  Future<void> start();
  Future<void> stop();
  Future<void> dispose();
  Stream<LocationSample> get samples;
  Stream<LocationError> get errors;
}

/// 可由地图点选直接写入坐标的位置源（仅课堂模拟实现支持）。
///
/// 地图点选拿到的 `LatLng` 已经是 GCJ02 地图坐标，调用方直接调用
/// [setManualPoint]，不要再 `gpsToMap`。真实 GPS 实现故意不实现本接口，
/// 避免页面在真实定位模式下误把点选坐标当成设备位置。
abstract interface class ManualPointSource {
  void setManualPoint(double latitude, double longitude);
}

/// 位置采集公共基类：精度过滤 + 断流看门狗。
///
/// 子类只实现数据源本身（[startSource] / [stopSource]）并在拿到原始样本时调用
/// [emitSample]。以下两件事由本类统一保证：
/// 1. `accuracyMeters > maxAccuracyMeters`（默认 50 米）的样本直接丢弃，不进流、
///    不会被上层上传；
/// 2. 连续 [stallTimeout]（默认 5 秒）没有可用样本时，自动 stop 后重新 start，
///    并通过 [errors] 发出一条 `fatal=false` 的 `RECOVERING`，页面可显示
///    “正在恢复定位”；恢复后首个样本到达即继续。
abstract class ResilientLocationProvider implements LocationProviderPort {
  ResilientLocationProvider({
    this.maxAccuracyMeters = 50,
    this.stallTimeout = const Duration(seconds: 5),
    this.watchdogInterval = const Duration(seconds: 1),
  });

  /// 精度阈值（米）：严格大于该值的样本丢弃。
  final double maxAccuracyMeters;

  /// 多久没有可用样本判定为断流。
  final Duration stallTimeout;

  /// 看门狗检查周期；测试可调小。
  final Duration watchdogInterval;

  final StreamController<LocationSample> _samples =
      StreamController<LocationSample>.broadcast();
  final StreamController<LocationError> _errors =
      StreamController<LocationError>.broadcast();

  Timer? _watchdog;
  DateTime? _lastAcceptedAt;
  bool _running = false;
  bool _recovering = false;
  bool _disposed = false;
  int _dropped = 0;

  @override
  Stream<LocationSample> get samples => _samples.stream;

  @override
  Stream<LocationError> get errors => _errors.stream;

  bool get isRunning => _running;

  bool get isRecovering => _recovering;

  /// 因精度不合格被丢弃的样本数（测试与诊断用）。
  int get droppedSamples => _dropped;

  @override
  Future<void> start() async {
    if (_disposed || _running) return;
    _running = true;
    _recovering = false;
    try {
      await startSource();
    } catch (_) {
      _running = false;
      rethrow;
    }
    if (!_running || _disposed) return;
    _lastAcceptedAt = DateTime.now();
    _watchdog = Timer.periodic(watchdogInterval, (_) => _checkStall());
  }

  @override
  Future<void> stop() async {
    if (_disposed) return;
    _running = false;
    _recovering = false;
    _watchdog?.cancel();
    _watchdog = null;
    await stopSource();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    await stop();
    _disposed = true;
    await _samples.close();
    await _errors.close();
  }

  /// 启动具体数据源（订阅 GPS 或启动模拟定时器）。抛异常表示启动失败。
  Future<void> startSource();

  /// 释放具体数据源的订阅/定时器；必须可重复调用。
  Future<void> stopSource();

  /// 子类拿到一条原始样本后调用：精度合格才进入 [samples]。
  void emitSample(LocationSample sample) {
    if (_disposed || !_running) return;
    if (sample.accuracyMeters > maxAccuracyMeters) {
      _dropped += 1;
      return;
    }
    _lastAcceptedAt = DateTime.now();
    _samples.add(sample);
  }

  /// 子类上报错误；[LocationError.fatal] 决定上层是否停止采样。
  void emitError(LocationError error) {
    if (_disposed || _errors.isClosed) return;
    _errors.add(error);
  }

  void _checkStall() {
    if (_disposed || !_running || _recovering) return;
    final last = _lastAcceptedAt;
    if (last == null) return;
    if (DateTime.now().difference(last) < stallTimeout) return;
    unawaited(_recover());
  }

  Future<void> _recover() async {
    _recovering = true;
    emitError(const LocationError(
      code: 'RECOVERING',
      message: '正在恢复定位',
      fatal: false,
    ));
    try {
      await stopSource();
      if (!_running || _disposed) return;
      await startSource();
      _lastAcceptedAt = DateTime.now();
    } catch (_) {
      emitError(const LocationError(
        code: 'RECOVERY_FAILED',
        message: '定位恢复失败，请检查权限或定位服务后重试',
      ));
      _running = false;
      _watchdog?.cancel();
      _watchdog = null;
    } finally {
      _recovering = false;
    }
  }
}
