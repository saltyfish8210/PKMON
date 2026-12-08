# 客户端单测交付（冉昕霖 · 12-07）

**交付日期**：2026-12-07
**阶段**：第二次迭代 · 12-07 客户端单测 ≥15 例
**代码分支**：`feature/ranxinlin-unit-tests-1207`
**基线**：`main@f66cebc`（12-05 轨迹页 PR #18 已合入）
**手册依据**：`05_冉昕霖.pdf` 4-3「单测（12-07，≥15 例）」与交付表 12-07 行

## 一、结论

| 项 | 结果 |
|---|---|
| `flutter analyze`（`--no-version-check analyze --no-pub`） | **No issues found!** |
| 全量客户端测试（`flutter test --no-pub`） | **174 passed / 3 skipped**（skipped 为真实后端集成用例） |
| 手册点名的三个模块 | 收藏解析 **13** 例、定位订阅 **15** 例、轨迹解析 **9** 例，合计 **37** 例 |
| 本轮新增 | **9 例**（其余为 11-30 / 12-03 / 12-05 已交付，未重复造） |

## 二、与既有测试的对照（避免重复）

| 手册场景 | 既有覆盖（未重复写） | 本轮新增 |
|---|---|---|
| 收藏解析：正常 | `collection_api_test.dart`「概览解析三个数量」；`collection_detail_api_test.dart`「图鉴解析条目…」「背包解析数量与倒序条目」 | — |
| 收藏解析：空列表 | `collection_api_test.dart`「空收藏解析为 0」 | 「图鉴空列表」「背包空列表」 |
| 收藏解析：字段缺失 | 既有只覆盖“类型不对/数量为负”（entries 不是数组、负数、背包非正） | 「概览缺 collectedSpeciesCount」「图鉴条目缺 speciesId」「背包缺 totalCount」 |
| 定位订阅：精度过滤 | `location_provider_test.dart`「大于 50 米丢弃，等于 50 米保留」 | — |
| 定位订阅：断流恢复 | `location_provider_test.dart`「超过阈值自动 stop/start…」「恢复失败发致命错误…」「stop 之后不再触发恢复」 | — |
| 定位订阅：stop 后不再发 | `simulated_location_provider_test.dart`「stop 后不再推送」 | 「stop 之后到达的样本不再下发」（基类语义，覆盖任意实现） |
| 轨迹解析：有效/无效混合 | `study_track_test.dart`「正常轨迹…」；`track_replay_test.dart`「分段：两端都有效才是实线段」 | — |
| 轨迹解析：空轨迹 | `study_track_test.dart`「空轨迹是合法数据」 | — |
| 轨迹解析：时间乱序 | 「正常轨迹…」里含一个乱序点并断言了排序 | 独立用例「时间乱序：输入倒序也按时间升序输出」 |
| 错误态：401 回登录 | `api_client_test.dart`「40101 触发一次 onUnauthorized」；`app_gate_test.dart`「401 后从主界面回到登录页」 | — |
| 错误态：断网/超时提示与重试 | `api_client_test.dart`「超时映射为 timeout」「网络异常映射为 network」；`track_page_test.dart`「加载失败显示错误态并可重试」；`capture_controller_test.dart` 超时恢复 | `collection_page_test.dart`「断网时显示重试，点击重试后恢复概览」「超时时显示重试，提示文案来自统一错误映射」 |

> 12-07 只补“手册点名但既有用例没覆盖”的边界，已有用例原样保留，不重复写。

## 三、逐条用例清单

### 3.1 收藏解析（13 例）

| 文件 | 用例 |
|---|---|
| `test/data/collection_api_test.dart` | 概览解析三个数量 · 空收藏解析为 0 · 负数数量视为契约违约 |
| `test/data/collection_detail_api_test.dart` | 图鉴解析条目、名称与首次收录时刻 · 图鉴未解锁条目 · 背包解析数量与倒序条目 · 背包条目数量非正 · 图鉴 entries 不是数组 |
| `test/data/collection_parsing_test.dart`（新增） | 图鉴空列表 · 背包空列表 · 概览缺 collectedSpeciesCount · 图鉴条目缺 speciesId · 背包缺 totalCount |

### 3.2 定位订阅（15 例）

| 文件 | 用例 |
|---|---|
| `test/location/location_provider_test.dart` | 精度 > 50 丢弃 / = 50 保留 · **stop 之后到达的样本不再下发**（新增）· 断流自动 stop/start 并发 RECOVERING · stop 后不再触发恢复 · 恢复失败发致命错误 · 工厂按 useDevice 选择实现 |
| `test/location/simulated_location_provider_test.dart` | 默认 3 秒推送 SIMULATED/GCJ02、stop 后不再推送 · 权限拒绝只发错误 · 点选 setPoint 后按新坐标采样 · ManualPointSource 运行中立即补发 · 离开区域偏移 |
| `test/location/device_location_provider_test.dart` | 精度过滤/断流/权限/服务关闭等真机实现单测（geolocator 替身） |

### 3.3 轨迹解析（9 例）

| 文件 | 用例 |
|---|---|
| `test/data/study_track_test.dart` | 正常轨迹（含有效/无效混合、排序）· **时间乱序独立用例**（新增）· 空轨迹 · 字段缺失 · 坐标越界/精度为负/状态未知 |
| `test/study/track_replay_test.dart` | 分段实线/虚线 · 暂停次数 · 暂停原因（含服务端优先）· 有效驻留秒数 |

### 3.4 错误态统一（第三周 12-07，无代码改动，补页面级用例）

- 401：`ApiClient` 的 `onUnauthorized` 在 `AppGate` 里接到 `AuthController.handleUnauthorized`，
  已登录时清会话并退回登录页；已有 `api_client_test` + `app_gate_test` 覆盖。
- 断网/超时：错误文案统一由 `ApiFailure` 提供（`连不上后端服务，请检查网络`、`请求超时，请稍后重试`），
  收藏页 / 轨迹页 / 外壳横幅都带「重试」；本轮补 `collection_page_test.dart` 两例把这条链路钉住。

## 四、复跑命令

```bash
cd client
flutter --no-version-check analyze --no-pub     # No issues found!（56.2s）
flutter --no-version-check test --no-pub        # 174 passed / 3 skipped（约 10s）
```

## 五、未执行 / 需要人工的部分

- **12-07 交付本身不需要真机**：全部是纯 Dart / Flutter 组件单测，已在本地跑完。
- 真机只针对“错误态统一”的可选复核（联网失败的提示与跳转），方法与 12-05 的 GPS 验收不重叠：
  1. 新机或恢复出厂后，开启开发者选项与 USB 调试；
  2. 电脑起后端（`--server.address=0.0.0.0`），手机与电脑同一 Wi-Fi；
  3. `flutter build apk --debug` 后 `adb install -r build/app/outputs/flutter-apk/app-debug.apk`，或直接 `flutter run -d <设备>`；
  4. 登录后依次测：
     - **401**：重启后端（内存库会清掉会话）→ 回 App 点「刷新账号数据」→ 应回登录页；
     - **断网**：开飞行模式 → 点刷新 → 应提示「连不上后端服务，请检查网络」并有重试；
     - **超时**：在 4180 端口起一个只 accept 不响应的本地 TCP 监听，或把服务端挂起 → 10 秒后应提示「请求超时，请稍后重试」；
  5. 每项截屏（含设备型号与时间），记入 `docs/stage4/真机回归清单.md` 对应档位。
- 演示包重打包不在本项范围。

## 六、文件清单

新增：

- `client/test/data/collection_parsing_test.dart`（5 例）
- `client/test/features/collection_page_test.dart`（2 例）

修改：

- `client/test/location/location_provider_test.dart`（+1 例：stop 后样本不再下发）
- `client/test/data/study_track_test.dart`（+1 例：时间乱序）

产品代码**未改**（12-07 只补测试；错误态接线已在 `ApiClient` / `AppGate` 中具备）。
