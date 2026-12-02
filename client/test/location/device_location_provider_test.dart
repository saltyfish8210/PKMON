import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pkmon_app/core/geo/coordinate_converter.dart';
import 'package:pkmon_app/core/location/device_location_provider.dart';
import 'package:pkmon_app/core/location/location_sample.dart';

class TestPositionFeed extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  final fixes = StreamController<Position>.broadcast();
  final services = StreamController<ServiceStatus>.broadcast();
  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async => permission;
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      fixes.stream;
  @override
  Stream<ServiceStatus> getServiceStatusStream() => services.stream;
}

Position fix({
  double latitude = 39,
  double longitude = 116,
  double accuracy = 8,
  DateTime? timestamp,
}) =>
    Position(
      longitude: longitude,
      latitude: latitude,
      timestamp: timestamp ?? DateTime.utc(2026, 11, 4, 11),
      accuracy: accuracy,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

void main() {
  late TestPositionFeed feed;
  late DeviceLocationProvider provider;
  late GeolocatorPlatform original;
  setUp(() {
    original = GeolocatorPlatform.instance;
    feed = TestPositionFeed();
    GeolocatorPlatform.instance = feed;
    provider = DeviceLocationProvider();
  });
  tearDown(() async {
    await provider.dispose();
    await feed.fixes.close();
    await feed.services.close();
    GeolocatorPlatform.instance = original;
  });

  test('拒绝、永久拒绝和服务关闭都不订阅；恢复后可以开始采样', () async {
    for (final p in [
      LocationPermission.denied,
      LocationPermission.deniedForever,
    ]) {
      feed.permission = p;
      await expectLater(provider.start(), throwsStateError);
      expect(feed.fixes.hasListener, isFalse);
    }
    feed.permission = LocationPermission.whileInUse;
    feed.enabled = false;
    await expectLater(provider.start(), throwsStateError);
    feed.enabled = true;
    await provider.start();
    expect(feed.fixes.hasListener, isTrue);
  });

  test('保留设备时刻，坐标换算为 GCJ02 并标注 GPS', () async {
    await provider.start();
    final time = DateTime.utc(2026, 11, 4, 11);
    final next = provider.samples.first;
    feed.fixes.add(fix(timestamp: time));
    final sample = await next;

    final expected = gpsToMap(39, 116);
    expect(sample.coordinateSystem, 'GCJ02');
    expect(sample.latitude, closeTo(expected.latitude, 1e-9));
    expect(sample.longitude, closeTo(expected.longitude, 1e-9));
    expect(sample.latitude, isNot(39));
    expect(sample.sampledAt, time);
    expect(sample.source, 'GPS');
  });

  test('精度大于 50 米的样本被丢弃，合格样本继续', () async {
    await provider.start();
    final samples = <LocationSample>[];
    final sub = provider.samples.listen(samples.add);

    feed.fixes.add(fix(accuracy: 60));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(samples, isEmpty);
    expect(provider.droppedSamples, 1);

    feed.fixes.add(fix(accuracy: 20));
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(samples.length, 1);

    await sub.cancel();
  });

  test('服务关闭时发错误并释放订阅；重新 start 可恢复', () async {
    await provider.start();
    final issue = provider.errors.first;
    feed.services.add(ServiceStatus.disabled);
    expect((await issue).message, contains('关闭'));
    await Future<void>.delayed(Duration.zero);
    expect(feed.fixes.hasListener, isFalse);
    await provider.start();
    await provider.stop();
    expect(feed.services.hasListener, isFalse);
  });

  test('断流超过阈值时自动 stop/start 并发出非致命 RECOVERING', () async {
    final stalling = DeviceLocationProvider(
      stallTimeout: const Duration(milliseconds: 60),
      watchdogInterval: const Duration(milliseconds: 15),
    );
    final errors = <LocationError>[];
    final sub = stalling.errors.listen(errors.add);
    try {
      await stalling.start();
      await Future<void>.delayed(const Duration(milliseconds: 140));
      final recovering = errors.where((e) => e.code == 'RECOVERING');
      expect(recovering, isNotEmpty);
      expect(recovering.first.fatal, isFalse);
      expect(recovering.first.message, contains('正在恢复定位'));
      expect(feed.fixes.hasListener, isTrue);
    } finally {
      await sub.cancel();
      await stalling.dispose();
    }
  });
}
