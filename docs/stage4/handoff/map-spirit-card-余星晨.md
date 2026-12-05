# 精灵标记与弹出卡片交接（余星晨 → 闫昕）

- **给谁**：闫昕（地图组件与真实地图主流程）
- **交付日期**：2026-12-05（手册原定 12-03）
- **代码位置**：分支 `feature/yuxingchen-stage4`，基线 `main@6396339`
- **代码提交**：`668ca8f`（`feat(map): 精灵标记与弹出卡片，返回保留地图状态`）
- **手册对应**：余星晨个人手册 4-1「精灵标记与卡片」（12-03）

## 一、怎么用（三行）

真实地图页 `MapHomePage` 已经接好，不需要额外调用：

```dart
// MapHomePage 内部：点标记 → 记下 _selected → 面板顶部出现 SpiritCard
SpiritMarker(spirit: nearbySpirit, onTap: () => _selectSpirit(nearbySpirit));
SpiritCard(spirit: nearbySpirit, catalogNumber: 2, onEncounter: openCapture);
```

两个组件在 `client/lib/features/map/spirit_marker.dart`、`spirit_card.dart`。

## 二、改了什么

| 文件 | 类型 | 说明 |
|---|---|---|
| `client/lib/features/map/spirit_marker.dart` | 新增 | 48×48 立绘 + 底部 10×6 尖角；点击只选中，不直接进答题页 |
| `client/lib/features/map/spirit_card.dart` | 新增 | 编号、名字、地点名、距离、「遇见」按钮、可选关闭 |
| `client/lib/features/map/map_home_page.dart` | 修改 | 标记点击 → 弹卡片；卡片「遇见」→ 原答题流程；返回后收起卡片并补刷附近列表 |
| `client/test/features/map/spirit_card_test.dart` | 新增 | 标记尺寸/回调、卡片字段与按钮、无编号时退回物种 ID |
| `client/test/features/map/map_home_page_test.dart` | 新增 | 标记几何 → 卡片 → 图鉴晚到补编号 → 答题页 → 返回，地图状态不丢 |

## 三、标记与卡片

- 标记：`Marker(width: 48, height: 54, alignment: Alignment.topCenter)`，
  立绘 48×48，底部尖角 6 像素，尖角正好落在坐标点上。
- 编号：优先从冉昕霖的 `CollectionState.dex` 里按 `speciesId` 取 `catalogNumber`，
  显示为 `No.002`；共享状态尚未加载或演示模式时退回显示 `speciesId`。
  卡片通过 `ListenableBuilder` 订阅同一份 `CollectionState`，图鉴晚到时编号会自己补上。
- 卡片内容：编号、名字、地点名（`regionName`）、`距你 N 米`、`遇见` 按钮；
  右上角可关闭。「遇见」按钮热区 64×44，不低于地图控件的 44 下限。
- 点标记时面板滚回顶部，避免卡片插在滚动区域上方、看起来像“没反应”。
- 同一区域多个遭遇仍沿用闫昕 `df3f0d7` 的偏移算法，不会完全重叠。

## 四、返回后的行为

- 点「遇见」进入 `CapturePage`；答题页由原 `CaptureController` 负责。
- 返回地图后：
  - 卡片自动收起；
  - 附近列表补刷一次（被捕获/过期的遭遇消失）；
  - 地图中心、缩放、「我在这里」坐标都由 `MapHomePage` 的 State 保留，不重置；
  - 收藏数字不单独再请求——答对时 `CaptureController` 已刷新冉昕霖的
    `CollectionState`，四个页面同源。

## 五、验收

```text
cd client
flutter --no-version-check analyze --no-pub     # No issues found!
flutter --no-version-check test --no-pub        # 164 passed, 3 skipped
flutter --no-version-check build web --no-pub   # ✓ Built build\web
```

新增用例：
- `test/features/map/spirit_card_test.dart`
  - `SpiritMarker` 尺寸 48×54、点击回调；
  - 卡片显示 `No.002`、名字、地点、`距你 12 米`，「遇见」与关闭回调；
  - 没有图鉴编号时显示 `study_spirit`。
- `test/features/map/map_home_page_test.dart`
  - 断言传给地图的标记是 `width 48 / height 54 / Alignment.topCenter`；
  - 点标记只弹卡片、不直接进答题页；
  - 图鉴晚到时卡片从 `study_spirit` 自动补成 `No.002`；
  - 点「遇见」进入 `CapturePage`；
  - 返回后卡片收起、标记仍在、`我在这里：39.99550, 116.31000` 保留，
    `MapScaffold` 的 State 实例不变（内部相机中心/缩放不重置），附近接口只补刷一次；
  - 全程 `/collection/*` 请求数为 0（收藏数字由 `CaptureController` 刷新共享状态）；
  - 面板滚下去后点标记，卡片会滚回顶部，「遇见」按钮可见可点。

## 六、跨模块说明

- `map_home_page.dart` 是闫昕 `df3f0d7` 的真实地图页面。本次在它基础上加
  `_selected` 状态、卡片与标记组件，以及仅供测试的 `mapBuilder` 注入口；
  附近数据解析、重叠偏移、答题控制器创建方式均未改。
- 收藏数字继续用冉昕霖的 `CollectionState`，没有新建第二份状态。
- 未改服务端 `NearbyController`：编号从图鉴共享状态取，避免动孙虹毅/闫昕的接口。

## 七、本次范围与限制

- 卡片放在信息面板顶部（>=900 右侧栏 / 600–900 底部抽屉 / <600 底部浮层），
  不额外做全屏模态；这样不会遮挡地图，也不会打断地图手势。
- 本次未重跑真机/浏览器截图；验收以 `flutter test` 的端到端组件用例与
  `flutter build web` 为准。真机三档走查按手册 12-06 与李宗晏的清单执行。
- `MapPage`（第一阶段示意地图）仍保留「点精灵直接遇见」的旧交互，
  本次只改真实地图 `MapHomePage`。
