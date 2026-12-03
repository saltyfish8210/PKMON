# 收藏共享状态（冉昕霖）

**交付日期**：2026-12-03
**阶段**：第二次迭代 · 12-03 捕获后四处联动
**代码分支**：`feature/ranxinlin-collection-state-1203`
**基线**：`main@34ff9ab`（`stage3` 已于 12-02 并入 main 并删除）
**手册依据**：`05_冉昕霖.pdf` 4-1「捕获后四处联动（12-03）」

## 一、一句话

新增 `CollectionState extends ChangeNotifier`，作为账号收藏的**唯一内存副本**；
外壳启动时调一次 `refresh()`，**每次捕获成功后也只调一次**；
地图收集数、图鉴、背包、统计（我的页「已收集种类」）四处都监听同一份状态，
页面自己不发收藏请求，用户不需要点任何刷新按钮。

## 二、改了什么

| 文件 | 类型 | 说明 |
|---|---|---|
| `client/lib/features/collection/collection_state.dart` | 新增 | `CollectionState`：`summary` / `dex` / `bag` / `loading` / `error`，`refresh()` 并发合并且失败保留上一份快照 |
| `client/lib/features/collection/collection_tabs.dart` | 新增 | `DexTab`、`BagTab`：只监听 `CollectionState`，无数据时用三态组件（`LoadingView` / `ErrorView` / `EmptyView`） |
| `client/lib/features/home_shell.dart` | 修改 | 删掉 `_collected/_totalSpecies/_dex/_bag` 四个分散字段；创建并持有 `CollectionState`；四个页面各用一个 `ListenableBuilder` 订阅它 |
| `client/lib/features/capture/capture_controller.dart` | 修改 | 可选注入 `CollectionState`：答对后调一次 `state.refresh()`，成功页数字与四处同源；未注入时保持原行为（答题骨架/独立演示） |
| `client/lib/features/map/map_home_page.dart` | 修改 | 透传共享状态给答题控制器（真实地图里答对同样只刷新那一份） |
| `client/test/features/collection_state_test.dart` | 新增 | 6 例：写入三块数据、仅概览、并发合并、通知次数、失败保留旧数据、dispose 后不发请求 |
| `client/test/features/collection_sync_test.dart` | 新增 | 2 例：答对后四处同时更新且请求数正确；答错返回不刷新、不多发请求 |
| `client/test/capture/capture_controller_test.dart` | 修改 | 1 例：注入共享状态时答对只刷新那一份，不再单独取概览 |

`capture_page.dart`、`map_page.dart`、`profile_page.dart`、`collection_page.dart` 均未改。

## 三、四处页面怎么监听

| 页面 | 显示的数字 | 监听方式 |
|---|---|---|
| 地图（页签 1） | 底部面板「收集 X / Y」 | `_withCollection` → `ListenableBuilder(listenable: _collection)` → `MapPage(collected:, totalSpecies:)` |
| 图鉴（页签 2） | 「图鉴 X / Y」+ 条目 | `DexTab(state: _collection)` 内部 `ListenableBuilder` |
| 背包（页签 3） | 「我的精灵 · N 只」 | `BagTab(state: _collection)` 内部 `ListenableBuilder` |
| 统计（页签 4「我的」） | 「已收集种类 X / Y」 | `_withCollection` → `ListenableBuilder` → `ProfilePage(collected:, totalSpecies:)` |

“统计”在本工程里对应「我的」页的“已收集种类”统计行（以及「我的收藏」页的概览）；
服务端 `/collection/stats`（按周/区域/物种）的独立统计页界面仍是 W3 待办，
不在 12-03 的四处联动范围内（手册与 `docs/stage4/demo-script-v2.md` 均注明界面尚在开发）。

## 四、行为保证

| 场景 | 行为 |
|---|---|
| 启动 | `HomeShell.initState` 建状态，`_connect()` 里刷新一次：`summary` → `dex` → `bag` → `nearby` |
| 答对后（地图页） | `CaptureController` 在 `CaptureCaptured` 之前调一次 `state.refresh()`；四个页面同时收到通知 |
| 答对后（真实地图页） | `MapHomePage` 透传同一个 `CollectionState`，同样只刷新一次；返回外壳时不再重复请求 |
| 答题页返回 | 只补 `nearby`，不再重复拉收藏（`collection_sync_test` 断言 `summary` 总共 2 次） |
| 答错返回 | 不刷新收藏，数字不变、请求数不变 |
| 并发调用 `refresh()` | 合并为同一份请求（返回同一个 Future） |
| 任一接口失败 | 保留上一份快照（四个页面不会一个新一个旧），`error` 非空；图鉴/背包页显示 `ErrorView` 可重试 |
| 退出登录 | 外壳销毁 → `CollectionState.dispose()`，不会再有通知 |
| 演示模式（未登录） | 没有账号客户端，不建状态，四个页签按 0/0 默认值渲染（与改动前一致） |

`CaptureController` 的成功页仍是原来的 `CaptureCaptured.summary`，只是数据来源从
“自己再取一次”变成“刷新共享状态后取回来”，所以成功页数字与返回后的四处一致。

## 五、开工前读了什么（对照手册“第二周开工前要读”）

| 手册要求 | 实际情况 | 处理 |
|---|---|---|
| 接口清单：`docs/api.md` + `docs/stage4/examples/`（孙虹毅/胡豪，11-27） | ✅ 存在；已读 `GET /collection/summary`、`/dex`、`/bag`、`/stats` 与 `examples/summary.json`、`dex.json`、`bag.json` | 直接按契约实现 |
| 三态组件：`client/lib/widgets/state_views.dart` 顶部注释（余星晨，12-02） | ⚠️ 文件不存在；实际交付为 `widgets/loading_view.dart`、`error_view.dart`、`empty_view.dart`（`986a3cc`，含 `state_views_test.dart`） | 按实际路径使用，未创建同名转发文件 |
| 轨迹样例：`docs/stage4/mocks/track.json`（董欣毓，11-30） | 12-05 才用；本次不依赖 | 未读、未用 |

## 六、验证

```
cd client
flutter --no-version-check analyze --no-pub     # No issues found!
flutter --no-version-check test --no-pub        # 152 passed, 3 skipped（真实后端用例默认跳过）
```

- 新增 9 例全部通过；`test/features/stage4_shell_test.dart`（四页同一批响应、请求顺序
  `summary,dex,bag,nearby`）在重构后**未改一行**仍然通过，说明对外行为与请求序列没变。
- 新增的 `collection_sync_test.dart` 就是手册判定标准的自动化版本：点「遇见攻城狮」→
  答对 →「返回地图」→ 依次切四个页签，断言 `收集 1 / 8`、`图鉴 1 / 8`、`我的精灵 · 1 只`、
  `1 / 8` 同时出现，且全程没有点任何刷新按钮。

### 6.1 真实浏览器自动化验收（已跑通）

用 dev profile 起真实后端 + `flutter build web` 打进 jar，再用 Chrome CDP 驱动网页版
（脚本在 `ui-harness`，见交付说明；不进仓库）：

1. 全新账号 `accept01` 登录 → 地图 `收集 0 / 8`、我的 `0 / 8`；
2. 我的 →「打开校园地图（附近精灵）」→ 真地图出现「攻城狮 · 图书馆 · 距你 0 米」；
3. 点它 → 答题 → 选 A →「成为伙伴了！已收集 1 / 8 种，累计捕获 1 次」；
4.「返回地图」→ 返回外壳，**全程没有点刷新**：
   - 我的 `已收集种类 1 / 8`；
   - 图鉴 `图鉴 1 / 8`，攻城狮 `×1`，其余 `未收录`；
   - 我的精灵 `我的精灵 · 1 只`，攻城狮 `×1`；
   - 地图 `收集 1 / 8`。
5. 网络（CDP 记录）：
   - `/collection/*` 总共 6 次 = 启动 1 组（summary/dex/bag）+ 捕获 1 组（summary/dex/bag）；
   - 之后切换四个页签 **0 次**新的收藏请求；
   - `/capture/*`：nearby → nearby → challenge → answer → nearby。

证据（截图）：`docs/stage4/evidence/ui-accept-1203/`
- `01-before-map.png`（捕获前 0/8）、`02-success.png`（成为伙伴了）、
  `03-profile-after.png`（我的 1/8）、`04-dex.png`（图鉴 1/8 + ×1）、
  `05-bag.png`（我的精灵 · 1 只）、`06-map-after.png`（收集 1/8）。

### 6.2 未执行

- 真机定位（本机无 Android SDK/设备）、演示包重新打包。
- 界面级“答错不刷新”只由组件用例覆盖，未再跑一遍浏览器自动化（题目随机，需人工选错）。


## 七、跨模块改动说明（请 owner 过目）

- `home_shell.dart`（最近提交：闫昕 `df3f0d7`）：12-03 的“四处页面”都挂在这个外壳里，
  共享状态只能在外壳这一层持有，所以必须改。改动集中在状态字段与四个页签的构建方式，
  没有改地图/自习/导航的行为。
- `map_home_page.dart`（闫昕 `df3f0d7`）：只加了一个可选 `collectionState` 参数并传给
  `CaptureController`；不传时行为与原来一致。
- `capture_controller.dart`（我自己的文件）：只加了可选 `collectionState` 与
  `_refreshCollection()`，不传时行为与原来完全一致（`capture_controller_test.dart` 全过）。
- `collection_page.dart`（闫昕）：**未改**。「我的收藏」保持“打开即加载”，打开时拿到的
  就是最新数据，不需要手动刷新；它不属于手册说的四个常驻页。

## 八、手动验收步骤（给演示/验收用）

1. 起服务端（4180）+ 客户端，用真实账号登录；
2. 在地图页点「遇见××」→ 答对选项；
3. 成功页点「返回地图」，**不要点任何刷新按钮**：
   - 地图底部显示 `收集 1 / 8`；
   - 切「图鉴」：`图鉴 1 / 8`，对应条目 `×1`；
   - 切「我的精灵」：`我的精灵 · 1 只`；
   - 切「我的」：`已收集种类 1 / 8`；
4. （可选）点「我的收藏」：概览/图鉴/背包三处数字与上面一致；
5. 反向验证：答错一题返回，四个数字都不变。
