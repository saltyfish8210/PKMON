# 地图容器与点选交接（余星晨 → 冉昕霖）

- **给谁**：冉昕霖（定位订阅 / 共享状态接入）
- **交付日期**：2026-11-29
- **代码位置**：分支 `feature/yuxingchen-stage4`，基线 `main@0ffc2d3`（当前与 `stage3` 同一提交）
- **手册对应**：余星晨个人手册 3-2「地图容器与控件」、3-3「点选生成位置」（11-30）

## 一、怎么用（三行）

```dart
MapScaffold(
  onPickLocation: (double lat, double lng) => controller.setSimulatedLocation(lat, lng),
  info: const NearbyPanel(), // 不传则显示默认的点选坐标卡片
);
```

组件在 `client/lib/features/map/map_scaffold.dart`，可直接放进任意有界容器（Scaffold body 即可）。

## 二、参数

| 参数 | 说明 |
|---|---|
| `controller` | `MapViewController?`，不传时内部自建；用于缩放/回中心 |
| `initialCenter` / `initialZoom` | 初始中心与缩放，默认校园中心、16.5 |
| `myLocation` | 外部「我的位置」；为 null 时点地图选中的点就是「我在这里」 |
| `markers` / `trackPoints` | 精灵标记 / 轨迹点，原样交给 `MapView` |
| `initialStyle` | `TileStyle.vector`（默认）或 `TileStyle.satellite` |
| `showCampusPoints` | 是否画闫昕内置的 5 个校园地点牌，默认 true |
| `onPickLocation(lat, lng)` | 点地图回调；**已是 GCJ-02 地图经纬度** |
| `info` | 信息面板内容；三档位置由容器自动摆放。容器只给有界高度，内容可传 Column（短信息）或 ListView（附近精灵列表，自己滚动） |
| `mapBuilder` | 仅供测试注入地图替身，业务不要传 |

## 三、控件与布局

- 右上：矢量 / 卫星切换，只切换 `TileStyle`，URL 全部来自 `tile_source.dart`，不要自己拼。
- 右下：＋ / － 缩放（`MapViewController.zoomIn/zoomOut`）、「回到我的位置」。
- `/#/map-demo` 的 AppBar 保留了闫昕交接文档里的「回到校园中心」（`controller.resetToCampus()`），方便按原验收项检查。
- 左下：图例（精灵 = 橙、我 = 主色、轨迹 = 蓝），附「底图 © 高德地图」。
- 所有控件：`SafeArea` + 离边 16px，点击热区 48×48（>= 44）。
- 三档（`ResponsivePanelLayout`）：
  - `>= 900`：地图铺满剩余宽度 + 右侧 320 信息栏；
  - `600–900`：地图铺满 + 底部抽屉；
  - `< 600`：地图全屏 + 底部浮层卡片。
- 图例与按钮会按底部面板高度自动上移，不会被抽屉遮住。

## 四、坐标口径（唯一要对齐的东西）

- 电脑点地图：`onTap` / `onPickLocation` 给的已经是**地图经纬度（GCJ-02）**，直接交给定位订阅，**不要再做 `gpsToMap()`**。
- 手机 GPS：`geolocator` 给的是 WGS-84 原始坐标，进地图/上报前必须先 `gpsToMap()`。
- 上传服务端：`coordinateSystem` 填 `GCJ02`，`source` 填 `GPS` 或 `SIMULATED`。

## 五、给 `MapViewController` 加的三个方法

`client/lib/features/map/map_view.dart` 只做了加法（原 `moveTo` / `resetToCampus` 不变）：

```dart
void zoomIn({double step = 1});
void zoomOut({double step = 1});
double? get currentZoom; // 地图未就绪为 null
```

`MapViewState` 用 `_map.camera.center/zoom` 实现，缩放夹在 14–19；`onMapReady` 前调用安全跳过。轨迹线颜色改为 `AppColors.track`（仅视觉）。

## 六、验收（已做）

- 单测：`client/test/features/map/map_scaffold_test.dart`
  - 点地图桩 → `onPickLocation` 收到 `39.99, 116.31`；
  - 点选后 `markers` 里出现对应坐标的「我在这里」标记；
  - 四个控件热区 >= 44×44，图层按钮可切换。
- 浏览器实测（`/#/map-demo`）：
  - `.../screenshots/yuxingchen-pick.png`：点地图后信息栏显示
    `你点的位置：39.995500, 116.310000`、`离「未名湖」约 200 米`，地图出现「我在这里」小人。
  - `.../screenshots/yuxingchen-satellite.png`：点右上图层按钮切到卫星图；
    连点 ＋/＋/－ 与「回到我的位置」无控制台报错。
  - 三档布局截图见 `layout-rules-余星晨.md`。

## 七、本次范围与限制

- 生产 `client/lib/features/map_page.dart` 仍是第一阶段的**示意地图**；本组件在 `/#/map-demo` 验收。真实地图替换 `map_page` 是后续集成项，不在本次提交里。
- 「点理科楼 → 10 秒内状态条变驻留中」的判定链路包含定位订阅 + 共享状态，不在本组件范围；本组件只负责回调坐标与画「我在这里」。
- `myLocation` 改变后会自动刷新标记；点选时内部也会记住最后一次点选，外部 `myLocation` 优先。
