# 位置回调约定（冉昕霖 → 余星晨）

**交付日期**：2026-12-01
**阶段**：第二次迭代 · 12-01 位置回调约定
**代码分支**：`feature/ranxinlin-location-callback-1201`
**代码提交**：`14b30e047b419430b5d84ef27b7397db122f709a`（基线 `stage3@356f38b`）
**前置**：11-30 定位订阅已合入 stage3（PR #12）

## 一、一句话约定

地图点选 `MapView.onTap(LatLng point)` 的 `point` **已经是 GCJ02 地图坐标**，
直接交给模拟位置源的 `ManualPointSource.setManualPoint(point.latitude, point.longitude)`：
**不要 `gpsToMap`**，**只在模拟模式调用**，真实 GPS 模式忽略点选。

```dart
if (location case final ManualPointSource source) {
  source.setManualPoint(point.latitude, point.longitude);
}
```

## 二、我这侧提供的接口

`client/lib/core/location/location_provider.dart`：

```dart
/// 可由地图点选直接写入坐标的位置源（仅课堂模拟实现支持）。
abstract interface class ManualPointSource {
  void setManualPoint(double latitude, double longitude);
}
```

- `SimulatedLocationProvider` 实现该接口；
- `DeviceLocationProvider` **故意不实现**，避免真实模式被点选覆盖；
- 旧方法 `setPoint(lat, lng)` 保留兼容，等价于 `setManualPoint`。

## 三、接线示例（可直接照抄）

```dart
import 'package:latlong2/latlong.dart';

import '../../core/location/location_factory.dart';
import '../../core/location/location_provider.dart';

// 1) 创建（真实/模拟由同一处开关决定）
final LocationProviderPort location = create(useDevice: useDevice);

// 2) 订阅：地图上的“我”永远用最新样本，不自己维护坐标
LatLng? myLocation;
final sub = location.samples.listen((sample) {
  setState(() {
    myLocation = LatLng(sample.latitude, sample.longitude);
  });
});
final errSub = location.errors.listen((e) {
  showBanner(e.message); // e.fatal=true 时才停止采样
});

await location.start();

// 3) 地图点选 → 写入模拟坐标（仅模拟模式）
MapView(
  myLocation: myLocation,
  onTap: (point) {
    if (location case final ManualPointSource source) {
      source.setManualPoint(point.latitude, point.longitude);
    }
  },
);

// 4) 页面销毁
await sub.cancel();
await errSub.cancel();
await location.stop();
await location.dispose();
```

切换真实/模拟时：重新 `create(useDevice: ...)` 并重新订阅，不要复用旧 provider；
真实模式下点选不会生效（`DeviceLocationProvider` 不实现 `ManualPointSource`）。

## 四、行为保证（已实现并有单测）

| 场景 | 行为 |
|---|---|
| 未 start 时设置坐标 | 先保存；`start()` 后第一条样本即该坐标 |
| 运行中设置坐标 | **立即补发一条**（页面马上看到移动），之后仍每 3 秒一条原地样本 |
| 连续点选 | 以最后一次为准，每次都会立即补发 |
| 样本字段 | `source=SIMULATED`、`coordinateSystem=GCJ02`、`accuracyMeters=12` |
| 真实模式 | `location` 不是 `ManualPointSource`，点选自然被忽略 |
| 坐标换算 | 点选坐标不换算；手机 GPS 才在 `DeviceLocationProvider` 内部 `gpsToMap` |

## 五、坐标规则（与 `map-component-闫昕.md` 一致）

1. 手机链路：geolocator 的 WGS84 → `gpsToMap()` → 地图 GCJ02 → 上传；
2. 地图点选：点选结果已是 GCJ02 → 直接传，不要再换；
3. 上传服务端：`coordinateSystem=GCJ02`、`source=GPS|SIMULATED`。

## 六、验收标准（你接完后自查）

- [ ] 模拟模式点地图任意点：`location.samples` 立即收到一条，经纬度与点选一致；
- [ ] 3 秒后再收到一条同坐标样本；地图上的“我”随点选移动；
- [ ] 自习页能上传该样本（`sampleAccepted=true`，需点在 `library_entrance` 区域内）；
- [ ] 真实定位模式点地图：位置不变、无模拟样本；
- [ ] 退出页面后不再有样本（subscription 已取消、provider 已 stop）。

## 七、测试与证据

- `flutter analyze`：No issues found!
- `flutter test test/location`：14/14 通过，其中
  “ManualPointSource：停止时保存坐标，运行中立即补发一条”直接覆盖本约定。
- 11-30 的测试与交接文档见 `location-subscription-冉昕霖.md`。

## 八、材料状态说明

手册“第二周开工前要读”列了 `docs/stage4/mocks/track.json`（董欣毓，11-30）与
`widgets/state_views.dart`（余星晨，12-02）。截至本阶段：
- `track.json` 尚未在 stage3 出现（12-05 轨迹页才用）；
- `state_views.dart` 未到 12-02 交付时间（12-03/12-05 才用）。
12-01 的回调约定不依赖这两份材料，故按实际可读材料（`map-component-闫昕.md` +
已合入的 11-30 代码）完成；若你要求严格等齐再开工，请告知，我可以暂停。

## 九、需要你回填

接好地图点选后，请在本文件末尾或群里回一句“已接”，并注明接入的页面/提交。
12-03 的收藏四处联动会复用同一个地图容器，需要这个入口先稳定。
