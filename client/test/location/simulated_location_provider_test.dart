import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/core/location/location_provider.dart';
import 'package:pkmon_app/core/location/location_sample.dart';
import 'package:pkmon_app/core/location/simulated_location_provider.dart';

void main() {
  test('默认每 3 秒推送 SIMULATED/GCJ02 样本，stop 后不再推送', () async {
    final defaults = SimulatedLocationProvider();
    expect(defaults.interval, const Duration(seconds: 3));
    await defaults.dispose();

    final provider = SimulatedLocationProvider(
      interval: const Duration(milliseconds: 50),
    );
    final received = <LocationSample>[];
    final sub = provider.samples.listen(received.add);

    await provider.start();
    await Future<void>.delayed(const Duration(milliseconds: 180));
    await provider.stop();
    final countAfterStop = received.length;
    await Future<void>.delayed(const Duration(milliseconds: 120));

    expect(countAfterStop, greaterThanOrEqualTo(2));
    expect(received.length, countAfterStop);
    expect(received.first.source, 'SIMULATED');
    expect(received.first.coordinateSystem, 'GCJ02');

    await sub.cancel();
    await provider.dispose();
  });

  test('simulatePermissionDenied 时只发错误不发样本', () async {
    final provider = SimulatedLocationProvider(simulatePermissionDenied: true);
    final errors = <LocationError>[];
    final samples = <LocationSample>[];
    final eSub = provider.errors.listen(errors.add);
    final sSub = provider.samples.listen(samples.add);

    await provider.start();
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(errors, isNotEmpty);
    expect(errors.first.code, 'PERMISSION_DENIED');
    expect(errors.first.fatal, isTrue);
    expect(samples, isEmpty);
    expect(provider.isRunning, isFalse);

    await eSub.cancel();
    await sSub.cancel();
    await provider.dispose();
  });

  test('地图点选 setPoint 后按新坐标原地采样', () async {
    final provider = SimulatedLocationProvider(
      interval: const Duration(milliseconds: 40),
    );
    provider.setPoint(39.9925, 116.326);
    final samples = <LocationSample>[];
    final sub = provider.samples.listen(samples.add);

    await provider.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(samples, isNotEmpty);
    expect(samples.last.latitude, closeTo(39.9925, 1e-9));
    expect(samples.last.longitude, closeTo(116.326, 1e-9));

    provider.setPoint(39.9900, 116.3100);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(samples.last.latitude, closeTo(39.9900, 1e-9));

    await sub.cancel();
    await provider.dispose();
  });

  test('ManualPointSource：停止时保存坐标，运行中立即补发一条', () async {
    final provider = SimulatedLocationProvider(
      interval: const Duration(seconds: 1),
    );
    expect(provider, isA<ManualPointSource>());
    final source = provider as ManualPointSource;
    source.setManualPoint(39.991863, 116.30988);

    final samples = <LocationSample>[];
    final sub = provider.samples.listen(samples.add);
    await provider.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(samples, isNotEmpty);
    expect(samples.last.latitude, closeTo(39.991863, 1e-9));
    expect(samples.last.longitude, closeTo(116.30988, 1e-9));

    final before = samples.length;
    source.setManualPoint(39.9900, 116.3100);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(samples.length, before + 1);
    expect(samples.last.latitude, closeTo(39.9900, 1e-9));

    await sub.cancel();
    await provider.dispose();
  });
}
