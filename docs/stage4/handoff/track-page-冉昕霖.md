# 轨迹回放页（冉昕霖）

**交付日期**：2026-12-05
**阶段**：第二次迭代 · 12-05 轨迹页面（地图画线 + 回放）
**代码分支**：`feature/ranxinlin-track-1205`
**基线**：`main@6396339`（12-03 收藏共享状态 PR #15 已于 12-05 合入）
**手册依据**：`05_冉昕霖.pdf` 4-2「轨迹页面（12-05）」

## 一、一句话

自习任务页新增「查看本次轨迹」入口；轨迹页三块内容：
地图（有效样本实线、无效样本浅色虚线 + 当前位置点）、可拖动时间轴（拖动/播放时点跟着走）、
信息条（有效驻留秒数、暂停次数、暂停原因），数据来自 `GET /study/tasks/{id}/track`。

## 二、改了什么

| 文件 | 类型 | 说明 |
|---|---|---|
| `client/lib/features/study/track_page.dart` | 新增 | 轨迹页：加载/失败/空态、地图 + 时间轴 + 信息条、播放与拖动 |
| `client/lib/features/study/track_replay.dart` | 新增 | 纯逻辑：分段（实线/虚线）、暂停次数、暂停原因、驻留秒数，单测直接覆盖 |
| `client/lib/data/model/study_models.dart` | 修改 | `TrackPoint` / `TrackView` 解析：校验坐标、精度、状态，按时间升序排序 |
| `client/lib/data/model/parsing.dart` | 修改 | 新增 `requireDouble`（轨迹 lat/lng/accuracy 用） |
| `client/lib/data/api/study_api.dart` | 修改 | 接口与 `HttpStudyApi.track()`：`GET /study/tasks/{id}/track` |
| `client/lib/features/study/fake_study_api.dart` | 修改 | Fake 记录上传过的样本，离线演示也能回放 |
| `client/lib/data/fakes/fakes.dart` | 修改 | `FakeStudyApi` 支持 `track()` 与注入轨迹 |
| `client/lib/features/study/study_page.dart` | 修改 | 「查看本次轨迹」入口（有任务时出现），并把 api 传给轨迹页 |
| `client/lib/features/map/map_view.dart` | 修改 | 新增 `trackPolylines`（分段样式），旧 `trackPoints` 仍生效 |
| `client/lib/features/map/map_scaffold.dart` | 修改 | 透传 `trackPolylines` |
| `client/lib/core/location/simulated_location_provider.dart` | 修改 | 默认坐标改图书馆真实坐标（见“跨模块说明”） |
| `client/test/study/track_replay_test.dart` | 新增 | 4 例：分段、暂停次数、暂停原因、驻留秒数 |
| `client/test/data/study_track_test.dart` | 新增 | 4 例：正常/空/字段缺失/非法坐标与状态 |
| `client/test/study/track_page_test.dart` | 新增 | 5 例：信息条 + 拖时间轴、播放、暂停原因中文化、空态、失败重试 |

## 三、口径与行为

| 项 | 规则 |
|---|---|
| 有效样本 | 服务端 `valid`（精度 ≤ 50 米且落在区域内） |
| 实线 / 虚线 | 相邻两点都有效 → 实线；任一端无效 → 浅色虚线 |
| 暂停次数 | 进入 `PAUSED` 的次数，连续多个 PAUSED 只算一次 |
| 暂停原因 | 任务快照有 `pauseReason` 时优先（`OUTSIDE`→离开区域、`NO_SIGNAL`→定位信号中断）；否则由暂停点推断：精度 > 50 米→定位精度不足，否则→离开区域 |
| 有效驻留 | 快照 `effectiveSeconds` 优先；没有快照时用相邻有效点时间差累加（单段上限 30 秒） |
| 时间轴 | `Slider` 按点索引；拖动或「播放回放」（700 ms/点）都会把地图移到当前点 |
| 空/错 | 空轨迹用 `EmptyView`，失败用 `ErrorView` 可重试，加载用 `LoadingView`（余星晨 12-02 三态组件） |

服务端轨迹**只有状态、没有原因文本**（见 `docs/api.md` 与 `track-api-董欣毓.md`），
所以原因做了“服务端优先 + 无效点推断”的两级处理，页面会如实区分。

## 四、开工前读了什么（对照手册“第二周开工前要读”）

| 手册要求 | 实际情况 | 处理 |
|---|---|---|
| 轨迹接口样例（含无效样本）：`docs/stage4/mocks/track.json`（董欣毓，11-30） | 实际路径是 `docs/stage4/handoff/mocks/track.json`（4 个点，含精度 68 与区域外的无效样本） | 已读，解析与绘制规则按它实现 |
| 轨迹接口交接：`docs/stage4/handoff/track-api-董欣毓.md` | ✅ 存在 | 已读字段与口径 |
| `docs/api.md` 的 `GET /study/tasks/{id}/track` | ✅ 存在 | 已读 |

## 五、验证

```
cd client
flutter --no-version-check analyze --no-pub     # No issues found!
flutter --no-version-check test --no-pub        # 165 passed, 3 skipped（真实后端用例默认跳过）
```

### 5.1 真实浏览器自动化（已跑通）

dev profile 真实后端 + `flutter build web` 打包 + Chrome CDP（脚本在 `ui-harness`，不进仓库）：

1. 用接口造一条任务：5 个基础样本（2 连有效 → 实线；精度 68 → 无效；区域外 → 无效；
   回到区域 → 有效）+ 2 个区域外样本（第 2 个把任务推进到 PAUSED），共 7 点；
2. UI：登录 `track01` → 我的 → 开始自习任务 → 「查看本次轨迹」；
3. 轨迹页实测：`第 1 / 7 点`、`有效驻留 3 秒`、`暂停次数 1 次`、`暂停原因 离开区域`；
4. 点时间轴 84% 处 → `第 6 / 7 点 · 20:42:47 · 无效 · 驻留中`，地图跳到该点；
5. 点「播放回放」→ `第 7 / 7 点 · 20:42:48 · 无效 · 已暂停`，自动停在终点；
6. CDP 网络记录：`GET /study/tasks/current`、`GET /study/tasks/{id}/track`（没有多余轮询）。

证据（截图）：`docs/stage4/evidence/ui-accept-1205/`
- `01-study-entry.png`（自习任务页入口）
- `02-track-page.png`（轨迹首帧：实线 + 浅色虚线、信息条、时间轴）
- `03-timeline-drag.png`（拖到第 6 点，地图跳到当前位置）
- `04-playback-end.png`（播放到第 7 点终点）

### 5.2 未执行

- 手机真机 GPS 轨迹（本机无 Android SDK/设备）。
- 演示包重新打包（`tools/demo` 那套）；演示包要用本次构建需重新打包。

## 六、跨模块改动说明（请 owner 过目）

- `map_view.dart` / `map_scaffold.dart`（闫昕）：只新增可选 `trackPolylines` 参数并把它传给
  `PolylineLayer`；不传时与原来完全一致（旧的 `trackPoints` 单线仍生效），`map_scaffold_test` 未改通过。
- `study_page.dart`（余星晨/孙虹毅）：加了「查看本次轨迹」按钮与保存 `StudyApi` 引用，原有流程未改。
- `simulated_location_provider.dart`（我 11-30 的文件）：默认坐标从旧占位点
  （39.9042, 116.4074）改为图书馆真实坐标（39.991863, 116.309880）。
  原因是 V8 迁移把 `library_entrance` 区域中心迁到真实图书馆，旧占位点离区域约 10 公里，
  课堂演示的模拟样本会一直判“区域外”，轨迹页拿不到有效点；坐标取值与
  `client/lib/core/geo/campus_points.dart` 的图书馆点一致。

## 七、手动验收步骤

1. 起服务端（4180）+ 网页版，登录真实账号；
2. 我的 →「开始自习任务（真实接口）」→「使用模拟位置开始」；
3. 等 2–3 条样本 → 点「演示：模拟离开区域」等 2 条 → 点「演示：回到区域内」等 1–2 条 →「结束任务」；
   若任务已触发精灵（演示参数 `required-seconds=4` 时很快），可先结束再进轨迹；
4. 点「查看本次轨迹」：
   - 地图上有效段是实线、离开区域/低精度段是浅色虚线；
   - 信息条显示有效驻留秒数、暂停次数、暂停原因（中文）；
   - 拖动时间轴或点「播放回放」，地图上的当前位置点按时间前进。
5. 也可用接口造数据复现：先用 `POST /study/tasks` 建任务，再按
   `POST /study/tasks/{id}/samples` 传「区域内精度 10 → 区域内精度 15 → 精度 68 → 区域外
   → 回到区域 → 连续两次区域外」7 条样本，然后按上面第 4 步查看。

## 八、需要回填

- 闫昕：轨迹页复用了 `MapScaffold`，请确认 12-05 验收时底图/缩放表现符合预期。
- 余星晨：入口按钮放在自习任务页，若你的页面改版请保留「查看本次轨迹」。
