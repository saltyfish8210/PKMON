# 三态组件交接（余星晨 → 冉昕霖、孙虹毅）

- **给谁**：冉昕霖、孙虹毅（图鉴 / 背包 / 收藏及其他列表页）
- **交付日期**：2026-12-05（手册原定 12-02）
- **代码位置**：分支 `feature/yuxingchen-stage4`，基线 `main@6396339`
- **代码提交**：`e480cb2`（`feat(client): 统一三态组件并接入图鉴/背包/收藏`）
- **手册对应**：余星晨个人手册 4-2「三态组件」（12-02）

## 一、怎么用（三行）

```dart
if (state.isLoading) return const StateView.loading();
if (state.isEmpty) return StateView.empty(message: '没有收藏', actionLabel: '去地图', onAction: goToMap);
if (state.hasError) return StateView.error(message: state.error!, onAction: reload);
```

组件在 `client/lib/widgets/state_views.dart`，顶部注释里也有同一段用法。
旧的 `LoadingView` / `ErrorView` / `EmptyView` 原样保留，其他页面不受影响；
`StateView` 只是给这三个已有组件一个统一入口，没有另画一套。

## 二、三个构造函数

| 构造 | 参数 | 行为 |
|---|---|---|
| `StateView.loading` | `message`（默认「正在加载…」） | 进度圈 + 说明 |
| `StateView.empty` | `message`、`title?`、`icon?`、`actionLabel?`、`onAction?` | 空态；不传 `title` 时把 `message` 当标题 |
| `StateView.error` | `message`、`actionLabel`（默认「重试」）、`onAction?` | 错误说明；有 `onAction` 才出现按钮 |

按钮只在同时给了 `actionLabel` 和 `onAction` 时出现，不会出现点不动的假按钮。

## 三、已经接入的三个页面

| 页面 | 文件 | 接入点 |
|---|---|---|
| 图鉴页签 | `client/lib/features/collection/collection_tabs.dart` → `DexTab` | 加载 / 空 / 失败 |
| 背包页签 | 同上 → `BagTab` | 加载 / 空 / 失败 |
| 我的收藏页 | `client/lib/features/collection/collection_page.dart` | 加载 / 失败（概览+图鉴+背包） |

三个页面都只 import `state_views.dart`，不再各自写 `CircularProgressIndicator`
或“加载中…”文案。图鉴、背包的数据仍来自冉昕霖的 `CollectionState`，页面自己不发请求。

## 四、改了什么

| 文件 | 类型 | 说明 |
|---|---|---|
| `client/lib/widgets/state_views.dart` | 新增 | `StateView.loading/empty/error`，内部委托已有三态组件 |
| `client/lib/features/collection/collection_tabs.dart` | 修改 | `DexTab`、`BagTab` 改接 `StateView` |
| `client/lib/features/collection/collection_page.dart` | 修改 | 加载/错误两块改用 `StateView`；数据加载逻辑与布局未动 |
| `client/test/widgets/state_views_test.dart` | 修改 | 新增 4 例：loading / empty（单文案）/ empty（标题+说明）/ error 重试 |
| `client/test/features/collection/collection_state_views_test.dart` | 新增 | 3 例：图鉴 / 背包 / 收藏在加载态都渲染 `StateView` |

## 五、验收

```text
cd client
flutter --no-version-check analyze --no-pub     # No issues found!
flutter --no-version-check test --no-pub        # 164 passed, 3 skipped
flutter --no-version-check build web --no-pub   # ✓ Built build\web
```

- 新增用例：`test/widgets/state_views_test.dart` 4 例 + 
  `test/features/collection/collection_state_views_test.dart` 3 例，全部通过。
- 判定“至少 3 个页面用同一套组件”：全仓搜 `StateView` 可见上述三个页面；
  三个页面的加载/空/失败分支都不再直接构造旧组件或写死提示。
  新加的 3 例直接断言三个页面在加载态渲染的是 `StateView`。
- 手册判定“别人写三行就能接上”：`state_views.dart` 顶部注释里最先是
  字面三行示例，下面才是带动作的完整写法。

## 六、跨模块说明

- `collection_page.dart` 原由闫昕维护（`df3f0d7` 后未改）。本次只把加载/错误两块
  换成 `StateView`，`_load()`、`FutureBuilder`、概览/图鉴/背包布局均未改。
- `collection_tabs.dart` 是冉昕霖 12-03 的共享状态页面；只替换三态组件，监听方式不变。

## 七、本次范围与限制

- 只迁移手册点名的图鉴、背包、收藏三处；登录页、演示模式等仍用旧组件，后续可逐页替换。
- 未新增全局主题或动画；视觉与旧组件完全一致。
