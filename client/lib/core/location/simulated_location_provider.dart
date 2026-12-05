import 'dart:async';

import 'location_provider.dart';
import 'location_sample.dart';

/// 电脑/课堂演示用位置流：默认每 3 秒原地发一条同坐标样本。
///
/// 默认坐标取图书馆（`core/geo/campus_points.dart`，GCJ02）。V8 迁移把
/// `library_entrance` 区域中心改到真实图书馆坐标后，旧的占位点（39.9042, 116.4074）
/// 离区域约 10 公里，驻留判定会一直“区域外”，课堂演示采不到有效样本。
///
/// 坐标可通过 [setPoint] 由地图点选设置；模拟坐标已经是 GCJ02 地图坐标，
/// 不要再做 gpsToMap 换算。UI 必须标注「模拟」，不得伪装真实到场。
class SimulatedLocationProvider extends ResilientLocationProvider
    implements ManualPointSource {
  SimulatedLocationProvider({
    this.interval = const Duration(seconds: 3),
    this.simulatePermissionDenied = false,
    double baseLatitude = 39.991863,
    double baseLongitude = 116.309880,
    super.maxAccuracyMeters,
    super.stallTimeout,
    super.watchdogInterval,
  })  : _latitude = baseLatitude,
        _longitude = baseLongitude;

  /// 采样间隔；测试可传入更短时长，默认 3 秒。
  final Duration interval;

  /// 为 true 时 start 只发权限错误，不推样本。
  final bool simulatePermissionDenied;

  double _latitude;
  double _longitude;
  Timer? _timer;
  int _seq = 0;

  /// 演示开关：样本坐标整体偏移到区域外（约 330 米），用于现场演示围栏越界与暂停。
  bool _outside = false;

  double get latitude => _latitude;

  double get longitude => _longitude;

  bool get isOutside => _outside;

  /// 地图点选回调：设置模拟坐标；运行中会立即补发一条，便于页面马上看到移动。
  ///
  /// 这是 [ManualPointSource] 的正式入口；[setPoint] 保留给旧调用方。
  @override
  void setManualPoint(double latitude, double longitude) {
    setPoint(latitude, longitude);
  }

  /// 地图点选回调：设置模拟坐标；运行中会立即补发一条，便于页面马上看到移动。
  void setPoint(double latitude, double longitude) {
    _latitude = latitude;
    _longitude = longitude;
    if (isRunning) _emit();
  }

  /// 切换「在区域内 / 在区域外」，下一条样本立即生效。
  void setOutside(bool outside) {
    if (_outside == outside) return;
    _outside = outside;
    if (isRunning) _emit();
  }

  @override
  Future<void> startSource() async {
    if (simulatePermissionDenied) {
      emitError(const LocationError(
        code: 'PERMISSION_DENIED',
        message: '模拟：定位权限被拒绝',
      ));
      await stop();
      return;
    }
    _emit();
    _timer = Timer.periodic(interval, (_) => _emit());
  }

  void _emit() {
    if (!isRunning) return;
    _seq += 1;
    final now = DateTime.now().toUtc();
    emitSample(LocationSample(
      sampleId: 'sim-${now.microsecondsSinceEpoch}-$_seq',
      latitude: _latitude - (_outside ? 0.003 : 0),
      longitude: _longitude,
      accuracyMeters: 12,
      sampledAt: now,
      coordinateSystem: 'GCJ02',
      source: 'SIMULATED',
    ));
  }

  @override
  Future<void> stopSource() async {
    _timer?.cancel();
    _timer = null;
  }
}
