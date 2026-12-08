import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/core/location/device_location_provider.dart';
import 'package:pkmon_app/core/location/location_factory.dart';
import 'package:pkmon_app/core/location/location_provider.dart';
import 'package:pkmon_app/core/location/location_sample.dart';
import 'package:pkmon_app/core/location/simulated_location_provider.dart';

class _TestProvider extends ResilientLocationProvider {
  _TestProvider({
    super.stallTimeout,
    super.watchdogInterval,
  });

  int starts = 0;
  int stops = 0;
  bool failStart = false;

  @override
  Future<void> startSource() async {
    starts += 1;
    if (failStart) throw StateError('start failed');
  }

  @override
  Future<void> stopSource() async {
    stops += 1;
  }

  void push(LocationSample sample) => emitSample(sample);
}

LocationSample sample({double accuracy = 10, double latitude = 39.9042}) =>
    LocationSample(
      sampleId: 's-${DateTime.now().microsecondsSinceEpoch}',
      latitude: latitude,
      longitude: 116.4074,
      accuracyMeters: accuracy,
      sampledAt: DateTime.now().toUtc(),
      coordinateSystem: 'GCJ02',
      source: 'SIMULATED',
    );

void main() {
  group('精度过滤', () {
    test('大于 50 米丢弃，等于 50 米保留', () async {
      final provider = _TestProvider();
      final received = <LocationSample>[];
      final sub = provider.samples.listen(received.add);
      await provider.start();

      provider.push(sample(accuracy: 50));
      provider.push(sample(accuracy: 50.1));
      await Future<void>.delayed(Duration.zero);

      expect(received.length, 1);
      expect(provider.droppedSamples, 1);

      await sub.cancel();
      await provider.dispose();
    });
  });

  group('停止后', () {
    test('stop 之后到达的样本不再下发', () async {
      final provider = _TestProvider();
      final received = <LocationSample>[];
      final sub = provider.samples.listen(received.add);
      await provider.start();

      provider.push(sample(accuracy: 10));
      await Future<void>.delayed(Duration.zero);
      expect(received, hasLength(1));

      await provider.stop();
      provider.push(sample(accuracy: 10));
      await Future<void>.delayed(Duration.zero);
      expect(received, hasLength(1));

      await sub.cancel();
      await provider.dispose();
    });
  });

  group('断流恢复', () {
    test('超过阈值自动 stop/start 并发出非致命 RECOVERING', () async {
      final provider = _TestProvider(
        stallTimeout: const Duration(milliseconds: 40),
        watchdogInterval: const Duration(milliseconds: 10),
      );
      final errors = <LocationError>[];
      final sub = provider.errors.listen(errors.add);
      await provider.start();

      await Future<void>.delayed(const Duration(milliseconds: 110));

      final recovering = errors.where((e) => e.code == 'RECOVERING').toList();
      expect(recovering, isNotEmpty);
      expect(recovering.first.fatal, isFalse);
      expect(recovering.first.message, '正在恢复定位');
      expect(provider.starts, greaterThanOrEqualTo(2));
      expect(provider.stops, greaterThanOrEqualTo(1));

      await sub.cancel();
      await provider.dispose();
    });

    test('stop 之后不再触发恢复', () async {
      final provider = _TestProvider(
        stallTimeout: const Duration(milliseconds: 30),
        watchdogInterval: const Duration(milliseconds: 10),
      );
      final errors = <LocationError>[];
      final sub = provider.errors.listen(errors.add);
      await provider.start();
      await provider.stop();

      await Future<void>.delayed(const Duration(milliseconds: 90));

      expect(errors, isEmpty);
      expect(provider.starts, 1);
      await sub.cancel();
      await provider.dispose();
    });

    test('恢复失败发致命错误并停止运行', () async {
      final provider = _TestProvider(
        stallTimeout: const Duration(milliseconds: 30),
        watchdogInterval: const Duration(milliseconds: 10),
      );
      final errors = <LocationError>[];
      final sub = provider.errors.listen(errors.add);
      await provider.start();
      provider.failStart = true;

      await Future<void>.delayed(const Duration(milliseconds: 90));

      final failed = errors.where((e) => e.code == 'RECOVERY_FAILED');
      expect(failed, isNotEmpty);
      expect(failed.first.fatal, isTrue);
      expect(provider.isRunning, isFalse);

      await sub.cancel();
      await provider.dispose();
    });
  });

  group('工厂', () {
    test('useDevice 选择不同实现', () async {
      final simulated = create(useDevice: false);
      expect(simulated, isA<SimulatedLocationProvider>());
      await simulated.dispose();

      final device = create(useDevice: true);
      expect(device, isA<DeviceLocationProvider>());
      await device.dispose();
    });
  });
}
