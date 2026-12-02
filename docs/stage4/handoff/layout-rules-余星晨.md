# 双端布局规则交接（余星晨 → 闫昕、冉昕霖）

- **给谁**：闫昕、冉昕霖（其他页面也按这套断点改）
- **交付日期**：2026-11-29
- **代码位置**：分支 `feature/yuxingchen-stage4`，基线 `main@0ffc2d3`（当前与 `stage3` 同一提交）
- **手册对应**：余星晨个人手册 3-1「去掉手机壳」（11-27）

## 一、三档规则

| 窗口宽度 | `WindowClass` | 布局 |
|---|---|---|
| `< 600` | `compact` | 内容全屏；信息放底部浮层卡片（inset 16），无边框、无侧栏 |
| `600 – 900` | `medium` | 内容铺满；信息放底部抽屉（带把手、可滚动） |
| `>= 900` | `expanded` | 内容铺满剩余宽度；信息放右侧 320 侧栏 |

网页版不再把 App 收进 412/620 固定宽度，任何窗口都铺满，**不会再有投影时的左右空白**。

## 二、怎么用（三行）

```dart
final WindowClass tier = LayoutBreakpoints.of(constraints.maxWidth); // 判档
// 需要「主内容 + 信息面板」时直接套：
ResponsivePanelLayout(content: map, panel: info);                   // 或 contentBuilder: (ctx, inset) => ...
```

- 断点、侧栏宽度、控件边距都在 `client/lib/core/tokens.dart` 的 `AppSpacing`，**不要写死 600/900/320**。
- `ResponsivePanelLayout` 在 `client/lib/core/layout/responsive_layout.dart`。
- `contentBuilder` 会收到底部面板占用的高度 `panelInset`，地图上的图例/按钮用它把 `bottom` 往上抬。

## 三、这次改了什么

- `client/lib/widgets/phone_frame.dart`：删除固定宽度与居中逻辑，任何宽度直接返回 `child`；`main.dart` 的 `builder` 接入点保留。
- 新增 `client/lib/core/layout/responsive_layout.dart`：`WindowClass` / `LayoutBreakpoints` / `ResponsivePanelLayout`。
- `client/lib/core/tokens.dart`：新增 `layoutMediumBreakpoint=600`、`layoutExpandedBreakpoint=900`、`infoSidebarWidth=320`、`mapControlMargin=16`、`mapControlMinSize=44`、`AppColors.track`；删除 `phonePreviewWidth`、`phonePreviewBreakpoint`、`webFullBleedBreakpoint`、`webContentWidth`。

## 四、验收标准（已做）

- 1920×1080、1440×900、800×900、412×915 四档截图：无空白边、无横向滚动。
  - `docs/stage4/handoff/screenshots/yuxingchen-1920x1080.png`
  - `.../yuxingchen-1440x900.png`
  - `.../yuxingchen-800x900.png`
  - `.../yuxingchen-412x915.png`
- 浏览器实测：`document.documentElement.scrollWidth == innerWidth`，`body` 的 `overflow-x` 为 `hidden`；`window.scrollTo(200,0)` 后 `scrollX` 仍为 0。
- 单测：`client/test/widgets/phone_frame_test.dart`、`client/test/core/layout/responsive_layout_test.dart` 覆盖三档与 900/899/600/599 边界。

## 五、其他页面可用的接法

- 用 `LayoutBreakpoints.of(width)` 判断后，`expanded` 档可用多列网格或 `ResponsivePanelLayout` 的右侧栏；
- 列表内容可用 960–1200 的最大内容宽度，页面背景仍铺满整屏。

## 六、本次范围

- 已落地「规则 + 地图页」；图鉴/背包/收藏/我的保持原布局直接铺满。
- `MapScaffold` 的交付见 `map-scaffold-余星晨.md`。
