# PKMon 服务端接口契约（docs/api.md）

> 维护：服务端部分由胡豪整理（11-27 交付，与孙虹毅的接口清单合并）。客户端部分由孙虹毅补充。
> 改动任何接口前先改本文件，再动代码；数字口径以「账号收藏记录」为唯一来源（见 collection 一节）。

## 1. 通用约定

- 服务地址：`http://127.0.0.1:4180`（默认 profile，仅本机监听）。
- 所有业务接口前缀：`/api/v1/`。
- 统一响应信封（所有接口，含错误）：

```json
{ "code": 0, "message": "ok", "data": { } }
```

- `code = 0` 表示成功；非 0 见错误码表。`data` 失败时为 `null`。
- 认证方式：`Authorization: Bearer <token>`（登录后获得）。任何接口都不接受在请求体里传 `userId`。
- 开发替身（仅 dev/test profile）：请求头 `X-Dev-User: <userId>`，不是认证，正式包一律关闭。

### 错误码

| code | 含义 | 触发场景 |
|------|------|----------|
| 0 | 成功 | — |
| 40001 | 参数错误 | 缺参数、JSON 不合法、类型不匹配 |
| 40101 | 未认证 | 缺 Authorization、token 无效或已撤销 |
| 40401 | 接口或资源不存在 | 路径不存在、任务/挑战编号查不到 |
| 50000 | 服务器内部错误 | 未分类异常（服务端日志可见原因） |
| 50301 | 认证服务暂不可用 | 历史坑：data 目录只读导致 H2 只读。11-28 起启动自检直接拦截该场景，正常情况不再出现 |

## 2. 启动自检（胡豪，11-28 交付）

服务在 Tomcat 就绪前依次检查，任一失败直接中止启动并打印中文指引：

1. **数据目录可写**（默认取数据源 URL 中的目录，dev profile 为 `server/data/`；可用 `pkmon.startup.data-dir` 覆盖）。失败输出：

   ```
   [启动检查失败] 数据目录不可写：<绝对路径>
   修复：在该目录执行 icacls . /grant "%USERNAME%":(OI)(CI)F /T /C  后重启
   ```

2. **临时目录可写**（`java.io.tmpdir`）。失败输出：

   ```
   [启动检查失败] 临时目录不可写：<绝对路径>
   修复：加 JVM 参数 -Djava.io.tmpdir=<可写目录> 后重启
   ```

3. 全部通过时日志第一屏出现：`[启动检查] data 可写=true tmp 可写=true (data=<绝对路径>)`。

随后打印一行环境核对：profiles、数据源 URL（不含口令）、已应用迁移版本。

## 3. 账号接口（实现：闫昕/胡豪，契约见孙虹毅清单）

| 方法 | 路径 | 请求体 | 成功返回 data |
|------|------|--------|----------------|
| POST | `/api/v1/auth/register` | `{username, password, nickname}` | `UserView {userId, username, nickname}` |
| POST | `/api/v1/auth/login` | `{username, password}` | `{token, expiresAt, user: UserView}` |
| GET | `/api/v1/users/me` | —（带 Bearer） | `UserView` |
| POST | `/api/v1/auth/logout` | `{}` 或无体 | `{}` |

错误：用户名已存在 / 密码不符等按统一信封返回业务码，不下发堆栈。

## 4. 收藏接口（口径统一，胡豪 11-30 交付）

**口径规则：账号收藏记录（capture_records）是唯一数据来源。** 同一账号依次调下面三个接口，数字必须互相对得上：

- `summary.collectedSpeciesCount == dex.collectedSpeciesCount == 去重物种数`
- `summary.captureCount == bag.captureCount == 收录记录条数`
- `Σ dex.entries[].captureCount == bag.captureCount`

一致性由 `CollectionCaliberHttpTest` 卡住，改坏口径测试会失败。

| 方法 | 路径 | data 结构 |
|------|------|-----------|
| GET | `/api/v1/collection/summary` | `{collectedSpeciesCount, totalSpeciesCount, captureCount}` |
| GET | `/api/v1/collection/dex` | `{collectedSpeciesCount, totalSpeciesCount, entries: [{speciesId, speciesName, captureCount}]}` |
| GET | `/api/v1/collection/bag` | `{captureCount, items: [{captureRecordId, spawnId, speciesId, speciesName, capturedAt}]}` |

## 5. 遭遇与答题接口

| 方法 | 路径 | 请求体 / 参数 | data |
|------|------|----------------|------|
| POST | `/api/v1/capture/challenge` | `{spawnId}` | `ChallengeResponse {challengeId, spawnId, speciesId, speciesName, questionId, questionText, options[{optionId,text}], expiresAt, sourceType}` |
| POST | `/api/v1/capture/answer` | `{challengeId, requestId, optionId}` | `AnswerResponse {challengeId, requestId, result, captureRecordId, speciesId}` |
| GET | `/api/v1/capture/challenges/{challengeId}` | — | `ChallengeStatusResponse {challengeId, status, captureRecordId, expiresAt, lastAttempt}` |

约束：正确答案不下发（判题只在服务端）；`requestId` 全局唯一、可重试幂等。

## 6. 自习任务接口

| 方法 | 路径 | 说明 |
|------|------|------|
| POST | `/api/v1/study/tasks` | `{regionId, requestId, locationSource}` → `TaskView` |
| POST | `/api/v1/study/tasks/{taskId}/samples` | `{sampleId, sampledAt(ISO 8601 UTC), latitude, longitude, accuracyMeters, coordinateSystem, source}` → `{task, sampleAccepted, rejectionReason}` |
| GET | `/api/v1/study/tasks/current` | 当前活动任务，无则 `task: null` |
| POST | `/api/v1/study/tasks/{taskId}/end` | `{requestId}` → `TaskView` |

## 7. 开发期辅助接口（仅 dev/test profile）

| 方法 | 路径 | 说明 |
|------|------|------|
| POST | `/api/v1/dev/spawns` | `{regionId, speciesId}` → `SpawnResponse {spawnId, regionId, speciesId, sourceType:"DEV_SIMULATED", expiresAt}` |

正式包（无 profile）调用返回 40101。

## 8. 本地瓦片读取方式（给闫昕，胡豪 12-06 交付脚本后生效）

1. `scripts/prefetch_tiles.ps1` 把校园范围 zoom 15–18 的瓦片拉到仓库根 `tiles/{z}/{x}/{y}.png`（已存在的跳过，可断点续拉）。
2. 客户端读取：**优先 `FileTileProvider('tiles/{z}/{x}/{y}.png')`；本地缺失时回落网络请求。**
3. 效果验收：断网后已浏览区域地图仍显示，不白屏。

## 9. 未定项（等对应负责人）

- 客户端侧接口约定：孙虹毅合入后在此文件继续编号。
- 内容数据 V5（`V5__seed_catalog_full.sql`）：孙虹毅 12-03 交付后，胡豪做空库/旧库迁移检查。
- 瓦片源地址与校园范围常量：闫昕 `features/map/tile_source.dart`、`campus_points.dart` 交付后填入预拉脚本默认参数。
