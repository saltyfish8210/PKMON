import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../geo/coordinate_converter.dart';
import 'location_provider.dart';
import 'location_sample.dart';

/// 手机定位：geolocator 前台采样，WGS84 原始经纬度先换算成 GCJ02 地图坐标。
///
/// 三条坐标规则（见 core/geo/coordinate_converter.dart 顶部注释）：
/// 1. geolocator 给的是 GPS 原始经纬度，上图和上传前必须 [gpsToMap]；
/// 2. 地图点选得到的已经是地图经纬度，不要再换；
/// 3. 上报服务端时 coordinateSystem 填 GCJ02，source 填 GPS 或 SIMULATED。
class DeviceLocationProvider extends ResilientLocationProvider {
  DeviceLocationProvider({
    super.maxAccuracyMeters,
    super.stallTimeout,
    super.watchdogInterval,
  });

  StreamSubscription<Position>? _positions;
  StreamSubscription<ServiceStatus>? _services;
  int _generation = 0;

  @override
  Future<void> startSource() async {
    final generation = ++_generation;
    await _cancelStreams();
    if (generation != _generation) return;

    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('系统定位已关闭，请开启后重试');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      throw StateError(
        permission == LocationPermission.deniedForever
            ? '请到系统设置中允许本应用使用位置，再返回重试'
            : '定位权限未授予，可授权后重试',
      );
    }
    if (generation != _generation) return;

    _services = Geolocator.getServiceStatusStream().listen(
      (state) {
        if (state == ServiceStatus.disabled && generation == _generation) {
          _fail('系统定位已关闭', code: 'SERVICE_DISABLED');
        }
      },
      onError: (Object _) {
        if (generation == _generation) _fail('无法读取定位服务状态');
      },
    );
    _positions =
        Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 0,
            intervalDuration: const Duration(seconds: 3),
          ),
        ).listen(
          (position) {
            if (generation != _generation) return;
            if (position.isMocked) {
              _fail('设备正在提供模拟定位，请改用课堂模拟位置', code: 'MOCKED');
              return;
            }
            final when = position.timestamp.toUtc();
            final mapPoint = gpsToMap(position.latitude, position.longitude);
            emitSample(LocationSample(
              sampleId: 'gps-${when.microsecondsSinceEpoch}',
              sampledAt: when,
              source: 'GPS',
              latitude: mapPoint.latitude,
              longitude: mapPoint.longitude,
              accuracyMeters: position.accuracy,
              coordinateSystem: 'GCJ02',
            ));
          },
          onError: (Object _) {
            if (generation == _generation) {
              _fail('定位中断，请检查权限和定位服务');
            }
          },
        );
  }

  void _fail(String message, {String code = 'LOCATION'}) {
    emitError(LocationError(code: code, message: message));
    unawaited(stop());
  }

  @override
  Future<void> stopSource() async {
    ++_generation;
    await _cancelStreams();
  }

  Future<void> _cancelStreams() async {
    final positions = _positions;
    final services = _services;
    _positions = null;
    _services = null;
    await positions?.cancel();
    await services?.cancel();
  }
}
