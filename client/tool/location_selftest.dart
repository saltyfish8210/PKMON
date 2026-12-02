// ignore_for_file: avoid_print
import 'dart:async';

import 'package:pkmon_app/core/location/simulated_location_provider.dart';

/// 11-30 自测脚本：默认 3 秒间隔、手动 stop/start 后 5 秒内恢复。
///
/// 运行（client 目录）：
///   dart run tool/location_selftest.dart
Future<void> main() async {
  final provider = SimulatedLocationProvider();
  final times = <DateTime>[];
  final sub = provider.samples.listen((sample) => times.add(sample.sampledAt));

  final startedAt = DateTime.now();
  await provider.start();
  await Future<void>.delayed(const Duration(seconds: 7));

  final gaps = <int>[];
  for (var i = 1; i < times.length; i++) {
    gaps.add(times[i].difference(times[i - 1]).inMilliseconds);
  }
  print('启动后 7 秒收到样本数：${times.length}');
  print('相邻样本间隔(ms)：$gaps');
  print('自测1 每 3 秒一条：${gaps.every((g) => g >= 2500 && g <= 4000)}');

  await provider.stop();
  final countAtStop = times.length;
  await Future<void>.delayed(const Duration(seconds: 1));
  print('停止 1 秒后新增样本：${times.length - countAtStop}（应为 0）');

  final restartAt = DateTime.now();
  await provider.start();
  await sub.cancel();
  final resumed = await provider.samples
      .first
      .timeout(const Duration(seconds: 5));
  final resumeMs = DateTime.now().difference(restartAt).inMilliseconds;
  print('重新 start 后首条样本耗时：${resumeMs}ms，坐标 '
      '${resumed.latitude},${resumed.longitude}');
  print('自测2 重新订阅 5 秒内恢复：${resumeMs <= 5000}');

  await provider.dispose();
  print('总耗时：${DateTime.now().difference(startedAt).inSeconds}s');
}
