# 定位订阅交接（冉昕霖 → 闫昕、余星晨）

**交付日期**：2026-11-29
**阶段**：第二次迭代 · 11-30 定位订阅
**代码分支**：`feature/ranxinlin-location-1130`（基线 `stage3@0ffc2d3`）
**成果提交**：`d96447969fefa37f7794b55b7ce57f5ad1075952`
**对应手册**：05_冉昕霖 第 3 节；开工输入为 `docs/api.md`、`docs/stage4/examples/`、
`map-component-闫昕.md` 与 `core/geo/coordinate_converter.dart`（手册写的
`core/location/location_source.dart` 实际由这两份材料承载，已按内容实施）。

## 一、给你什么

| 文件 | 作用 |
|---|---|
| `client/lib/core/location/location_provider.dart` | `LocationProviderPort` 接口 + `ResilientLocationProvider` 公共基类（精度过滤、断流看门狗） |
| `client/lib/core/location/device_location_provider.dart` | 手机 GPS：geolocator → `gpsToMap()` → GCJ02、source=GPS |
| `client/lib/core/location/simulated_location_provider.dart` | 电脑模拟：默认每 3 秒原地一条，`setPoint()` 接地图点选，`setOutside()` 保留课堂演示 |
| `client/lib/core/location/location_factory.dart` | `create({required bool useDevice})` 一键切换真实/模拟 |
| `client/lib/core/location/location_sample.dart` | `LocationError` 增加 `fatal`；`RECOVERING` 为非致命提示 |
| `client/lib/features/study/study_controller.dart` | 非致命定位错误只提示、不清空监听；新样本到达后清除“正在恢复定位” |
| `client/tool/location_selftest.dart` | 3 秒采样 + stop/start 恢复自测脚本 |

## 二、怎么用（三行）

```dart
final LocationProviderPort location = create(useDevice: false); // true=手机 GPS
location.samples.listen((s) => controller.uploadSample(s));
location.errors.listen((e) => showBanner(e.message)); // e.fatal 决定是否停止采样
await location.start(); // 页面销毁时 await stop() / dispose()
```

地图点选（给余星晨）：`SimulatedLocationProvider.setPoint(lat, lng)`；点选拿到的是
GCJ02 地图坐标，直接传，**不要再 gpsToMap**（见 `map-component-闫昕.md` 第四节）。

## 三、必须实现的行为（已落地）

| 行为 | 实现 |
|---|---|
| 精度过滤 | `accuracyMeters > 50` 的样本在基类丢弃，不进 `samples`，不会上传；`droppedSamples` 可查 |
| 断流恢复 | 连续 5 秒无合格样本 → `stop()` 后 `start()` 重订阅，发 `RECOVERING`（`fatal=false`，文案“正在恢复定位”） |
| 来源标注 | 真实：`source=GPS`、`coordinateSystem=GCJ02`（经 gpsToMap）；模拟：`SIMULATED`、`GCJ02` |
| 恢复失败 | 重订阅抛异常时发 `RECOVERY_FAILED`（`fatal=true`），停止看门狗，由页面提示重试 |

默认值可注入：`stallTimeout`（默认 5s）、`watchdogInterval`（默认 1s）、
`maxAccuracyMeters`（默认 50），测试用短时长。

## 四、验收标准与实测结果

- **模拟实现每 3 秒一条**：`dart run tool/location_selftest.dart` →
  7 秒 3 条，间隔 `3019ms / 2998ms`；`自测1=true`。
- **手动停掉再开 5 秒内恢复**：stop 后 1 秒新增 0 条；重新 start 后首条 `3004ms`，
  坐标 `39.9042,116.4074`；`自测2=true`。
- **精度过滤**：单测覆盖 50 米保留、50.1 米丢弃、`droppedSamples=1`。
- **断流恢复**：单测覆盖自动 stop/start、`RECOVERING` 非致命、stop 后不再恢复、
  恢复失败发致命错误并停止。
- **页面提示**：StudyController 单测断言 `lastError=正在恢复定位` 且 `listening` 仍为 true。
- **静态与回归**：`flutter analyze` → No issues found!；
  `flutter test test/location test/study` → 18/18；
  全量 `flutter test` → 134 通过 + 3 跳过（集成用例默认跳过）；
  `flutter build web --release` → 成功。

## 五、真机验证方法（需要你/接收方用设备手工执行）

本机无 Android SDK 与真机，以下未实测，供闫昕接真机链路时执行：

1. 后端：`java -jar server/target/pkmon-server-0.1.0.jar --server.address=0.0.0.0`
   （真机与电脑同一局域网，放行 4180 端口）。
2. 客户端：`cd client && flutter run --dart-define=API_BASE=http://<电脑局域网IP>:4180`。
3. 登录 → 自习 → “使用设备定位开始”，授予“使用期间”定位权限。
4. 预期：页面显示采样中；服务端 `/study/tasks/{id}/samples` 收到 `source=GPS`、
   `coordinateSystem=GCJ02` 的样本。
5. 断流恢复：下拉通知栏关闭“位置信息”约 5 秒 → 页面出现“正在恢复定位”；
   重新打开位置 → 5 秒内恢复采样，提示消失（若系统权限被永久拒绝，应提示去设置）。
6. 精度过滤：在室内或使用可设置精度的模拟定位工具，把 accuracy 调到 >50 米 →
   服务端不应收到该样本，客户端 `droppedSamples` 增加。
7. 记录：截图页面状态 + 服务端样本日志（脱敏，不含 token）。

## 六、需要接收方接的线

- **余星晨**：地图 `onTap(LatLng)` → `setPoint(lat, lng)`；`MapView.myLocation` ←
  `samples` 的最新一条。接口约定说明我在 12-01 阶段单独交付。
- **闫昕**：真机 GPS 权限、定位服务开关、后台策略；本轮 `DeviceLocationProvider`
  只保证前台采样与断流重订阅。
- **赵冠钧/StudyController 负责人**：我改了 `study_controller.dart` 的 6 行错误处理
  （非致命错误不停止监听、样本到达清除恢复提示），请复核是否符合你方设计。

## 七、已知限制

1. 本机无 Android SDK/真机，真实 GPS 链路未实测（模拟实现与单测已覆盖协议与恢复逻辑）。
2. `client/pubspec.lock` 未提交：本机 Flutter 3.47.6 下 `pub get` 改写了锁文件
   （87 项传递依赖），按共享文件约定还原；是否更新由余星晨统一决定。
3. 手册中的文件名 `location_source.dart` 与实际交付不一致，已按
   `coordinate_converter.dart` 顶部注释放实施，建议后续手册同步。
4. `study_controller.dart` 属跨模块改动，已控制在错误处理范围内，需原作者确认。
