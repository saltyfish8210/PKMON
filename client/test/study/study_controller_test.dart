import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/core/location/location_provider.dart';
import 'package:pkmon_app/core/location/simulated_location_provider.dart';
import 'package:pkmon_app/features/study/fake_study_api.dart';
import 'package:pkmon_app/features/study/study_controller.dart';

/// 只启动、不产样本的提供者，用于验证断流恢复提示。
class _StallingProvider extends ResilientLocationProvider {
  _StallingProvider({super.stallTimeout, super.watchdogInterval});

  @override
  Future<void> startSource() async {}

  @override
  Future<void> stopSource() async {}
}

void main() {
  test('Controller 只按 Fake 响应更新，dispose 停止采样', () async {
    final location = SimulatedLocationProvider(
      interval: const Duration(milliseconds: 40),
    );
    final api = FakeStudyApi(dwellSamplesToTrigger: 3);
    final controller = StudyController(api: api, location: location);

    await controller.startStudy();
    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(controller.view.task, isNotNull);
    expect(controller.view.simulated, isTrue);
    // 状态必须来自 Fake，不能是客户端凭空写的非法值
    expect(
      ['WAITING', 'DWELLING', 'PAUSED', 'TRIGGERED', 'ENDED'],
      contains(controller.view.status),
    );

    await controller.endStudy();
    expect(controller.view.status, 'ENDED');
    expect(location.isRunning, isFalse);

    controller.dispose();
  });

  test('断流恢复只提示“正在恢复定位”，不清空监听状态', () async {
    final location = _StallingProvider(
      stallTimeout: const Duration(milliseconds: 30),
      watchdogInterval: const Duration(milliseconds: 10),
    );
    final controller = StudyController(
      api: FakeStudyApi(),
      location: location,
    );

    await controller.startStudy();
    await Future<void>.delayed(const Duration(milliseconds: 120));

    expect(controller.view.lastError, '正在恢复定位');
    expect(controller.view.listening, isTrue);

    await controller.endStudy();
    controller.dispose();
  });
}
