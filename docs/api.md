# PKMon M06 · 接口手册

M06 原始基线：`stage3@e4a6ccb`；2026-12-14 在 `main@52d7b94` 基础上复核 V1–V9、图鉴与附近策略。账号为公共前置；业务分自习、捕获、收藏三组。下文相对路由的统一前缀为 `/api/v1`。除注册、登录外，均传 `Authorization: Bearer <token>`。成功 HTTP 200 且 `code=0`；错误码表在文末。

## 从空库复现

在 `server` 目录执行（JDK 17+、Maven）：

```sh
mvn -DskipTests package
java -jar target/pkmon-server-0.1.0.jar --spring.profiles.active=dev --server.address=127.0.0.1 --server.port=4191 --spring.datasource.url=jdbc:h2:mem:m06 --pkmon.study.rules.required-seconds=3
```

另开终端，在仓库根目录运行 `python scripts/stage4_smoke.py`。脚本实际调用 `curl`，创建两个临时账号，从注册登录跑到自习、采样、附近、捕获、收藏、结束和退出。另用 dev 造遭遇验证连续出题；不需要手抄 ID。加 `--examples docs/stage4/examples` 可重新采集；脚本先注销令牌，再保存响应。请勿对正式库运行。

以下为 POSIX shell 单接口示例：`BASE=http://127.0.0.1:4191/api/v1`；`TOKEN` 取 login 的 `data.token`，`TASK_ID`、`SPAWN_ID`、`CHALLENGE_ID` 分别来自创建任务、达标样本、取题响应。采样前 `UTC_NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ)`，每个新样本更换 sampleId。示例来自隔离的 dev/JDBC/H2 服务，时间为 UTC，令牌已注销并脱敏。`nearby` 与 `dex` 为 12-14 重采（驻留 3 秒），其他历史样例保留原 ID、坐标和阈值（驻留 2 秒），勿跨批次复用 ID。正常默认 600 秒；下文 curl 与冒烟脚本采用 V8 图书馆中心（39.991863, 116.309880）。[12-05 实测样例](stage4/handoff/api-contract-孙虹毅.md)。

## 统计和出题口径

图鉴分母是目录物种数；已收种类数等于背包条目数；收录总只数等于背包各条目数量之和。不要把“种”和“只”直接比较。附近接口只列已生成的遭遇，不会因查询而发奖。本地验收使用模拟定位；接口返回最近的至多 20 项，客户端按各项经纬度绘制标记。

固定数据集：`server/src/main/resources/catalog/stage4.json`，包含归属物种、选项和标准答案，仅供服务端/测试使用。V5 补齐既有 V3/V4，V9 增量同步[题库修订与立绘键](stage4/catalog-review.md)，不改写已执行迁移；`Stage4CatalogTest` 逐项比对。新账号首题为该物种的基础题；其后优先从该物种未在最近九个挑战内出现的题中随机选择，耗尽才从公共题池补位，所以连续十次新挑战不重复。重开同一有效挑战不是重新抽题。

### POST /auth/register

作用：注册本地账号。

请求：{"username":"m06_demo","password":"example_pass_42","nickname":"演示用户"}

可能错误：40001、40901、50301。

示例：
```sh
curl -sS -X POST "$BASE/auth/register" -H "Content-Type: application/json" --data '{"username":"m06_demo","password":"example_pass_42","nickname":"演示用户"}'
```

返回 200 · [真实响应](stage4/examples/register.json)：
```json
{"code":0,"message":"ok","data":{"userId":"b12e0660-1bf6-494d-8a9d-a3a1ee243d2b","username":"m06_9fab6a94_abe","nickname":"接口验收"}}
```

### POST /auth/login

作用：取得 Bearer 会话。

请求：{"username":"m06_demo","password":"example_pass_42"}

可能错误：40001、40101、50301。

示例：
```sh
curl -sS -X POST "$BASE/auth/login" -H "Content-Type: application/json" --data '{"username":"m06_demo","password":"example_pass_42"}'
```

返回 200 · [真实响应](stage4/examples/login.json)：
```json
{"code":0,"message":"ok","data":{"token":"<REDACTED>","expiresAt":"2026-11-25T02:32:56.369723400Z","user":{"userId":"b12e0660-1bf6-494d-8a9d-a3a1ee243d2b","username":"m06_9fab6a94_abe","nickname":"接口验收"}}}
```

### GET /users/me

作用：查询当前用户。

请求：无请求体。

可能错误：40101、50301。

示例：
```sh
curl -sS -X GET "$BASE/users/me" -H "Authorization: Bearer $TOKEN"
```

返回 200 · [真实响应](stage4/examples/me.json)：
```json
{"code":0,"message":"ok","data":{"userId":"b12e0660-1bf6-494d-8a9d-a3a1ee243d2b","username":"m06_9fab6a94_abe","nickname":"接口验收"}}
```

### POST /study/tasks

作用：开始自习；同一请求可重放。

请求：{"regionId":"library_entrance","requestId":"start-001","locationSource":"SIMULATED"}

可能错误：40001、40101、40401、40902、40903、40904。

示例：
```sh
curl -sS -X POST "$BASE/study/tasks" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" --data '{"regionId":"library_entrance","requestId":"start-001","locationSource":"SIMULATED"}'
```

返回 200 · [真实响应](stage4/examples/tasks.json)：
```json
{"code":0,"message":"ok","data":{"taskId":"740582c4-5fff-4c4f-8ea4-393c76bb56a7","regionId":"library_entrance","status":"WAITING","pauseReason":null,"effectiveSeconds":0,"requiredSeconds":2,"spawnId":null,"serverTime":"2026-11-24T18:32:56.557111700Z","locationSource":"SIMULATED"}}
```

### GET /study/tasks/current

作用：读取当前任务；没有任务时 data.task 为 null。

请求：无请求体。

可能错误：40101。

示例：
```sh
curl -sS -X GET "$BASE/study/tasks/current" -H "Authorization: Bearer $TOKEN"
```

返回 200 · [真实响应](stage4/examples/current.json)：
```json
{"code":0,"message":"ok","data":{"task":{"taskId":"740582c4-5fff-4c4f-8ea4-393c76bb56a7","regionId":"library_entrance","status":"WAITING","pauseReason":null,"effectiveSeconds":0,"requiredSeconds":2,"spawnId":null,"serverTime":"2026-11-24T18:32:56.816847400Z","locationSource":"SIMULATED"}}}
```

### POST /study/tasks/{id}/samples

作用：上传定位样本。sampledAt 为当前 UTC 时间；坐标系须与区域一致。业务拒绝样本时检查 sampleAccepted 与 rejectionReason，不一定是 HTTP 错误。

请求：{"sampleId":"sample-001","latitude":39.991863,"longitude":116.309880,"accuracyMeters":8,"sampledAt":"${UTC_NOW}","coordinateSystem":"GCJ02","source":"SIMULATED"}

可能错误：40001、40101、40301（禁用模拟遭遇）、40401、40902、40903。

示例：
```sh
curl -sS -X POST "$BASE/study/tasks/${TASK_ID}/samples" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" --data "{\"sampleId\":\"sample-001\",\"latitude\":39.991863,\"longitude\":116.309880,\"accuracyMeters\":8,\"sampledAt\":\"${UTC_NOW}\",\"coordinateSystem\":\"GCJ02\",\"source\":\"SIMULATED\"}"
```

返回 200 · [真实响应](stage4/examples/samples.json)：
```json
{"code":0,"message":"ok","data":{"taskId":"740582c4-5fff-4c4f-8ea4-393c76bb56a7","regionId":"library_entrance","status":"TRIGGERED","pauseReason":null,"effectiveSeconds":2,"requiredSeconds":2,"spawnId":"04467119-54e0-3031-825b-5e59e7af16bc","serverTime":"2026-11-24T18:33:00.211729400Z","sampleAccepted":true,"rejectionReason":null}}
```

### GET /capture/nearby

作用：取本用户有效且尚未捕获的遭遇。忽略已停用区域和目录中不存在的物种。没有匹配时返回 `items=[]`。

请求：`lat`、`lng`、`radius` 均为必填有限数值；纬度范围 `[-90,90]`，经度范围 `[-180,180]`，使用区域坐标系（内置区域为 GCJ02）。

- `radius` 单位米，接受 `[0,20000]`，负数或超上限报 `40001`。`0 ≤ radius < 50` 按 50 米查询，范围包含边界。例如距中心 39 米的遭遇，传 0 也可见，距中心 51 米则不可见。
- 按未舍入距离过滤并升序排序，距离相同按 `spawnId` 字典序升序，再取前 **20** 条。仅返回的 `distanceMeters` 四舍五入到整数米。
- `iconKey` 与图鉴 `imageKey` 相同，是不带路径和扩展名的物种短键。

可能错误：40001、40101。

示例：
```sh
curl -sS -X GET "$BASE/capture/nearby?lat=39.992213&lng=116.309880&radius=200" -H "Authorization: Bearer $TOKEN"
```

返回 200 · [真实响应](stage4/examples/nearby.json)：
```json
{"code":0,"message":"ok","data":{"items":[{"spawnId":"c419890e-1249-3a2d-b6d3-d26d437c014b","speciesId":"study_spirit","name":"自习精灵","iconKey":"study_spirit","distanceMeters":39,"regionName":"图书馆","latitude":39.991863,"longitude":116.30988}]}}
```

### POST /capture/challenge

作用：取题或复用该遭遇尚未过期的挑战。

请求：{"spawnId":"${SPAWN_ID}"}

可能错误：40001、40101、40401、40903、41001、50302。

示例：
```sh
curl -sS -X POST "$BASE/capture/challenge" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" --data "{\"spawnId\":\"${SPAWN_ID}\"}"
```

返回 200 · [真实响应](stage4/examples/challenge.json)：
```json
{"code":0,"message":"ok","data":{"challengeId":"e0b9d184-1b88-4d6f-9eeb-27a0e1f565ce","spawnId":"04467119-54e0-3031-825b-5e59e7af16bc","speciesId":"study_spirit","speciesName":"自习精灵","questionId":"study_spirit_001","questionText":"连续学习 25 分钟后休息 5 分钟，这种时间管理方法通常叫什么？","options":[{"optionId":"A","text":"番茄工作法"},{"optionId":"B","text":"康奈尔笔记法"},{"optionId":"C","text":"费曼学习法"}],"expiresAt":"2026-11-24T18:38:00.577213Z","sourceType":"DEV_SIMULATED"}}
```

### POST /capture/answer

作用：提交选项。重试请复用 requestId；不同作答使用新 ID。

请求：{"challengeId":"${CHALLENGE_ID}","requestId":"answer-001","optionId":"A"}

可能错误：40001、40101、40401、40902、41001、50302。

示例：
```sh
curl -sS -X POST "$BASE/capture/answer" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" --data "{\"challengeId\":\"${CHALLENGE_ID}\",\"requestId\":\"answer-001\",\"optionId\":\"A\"}"
```

返回 200 · [真实响应](stage4/examples/answer.json)：
```json
{"code":0,"message":"ok","data":{"challengeId":"e0b9d184-1b88-4d6f-9eeb-27a0e1f565ce","requestId":"d6cfc5d9-c1d4-461e-a2a2-bebfff436494","result":"CORRECT","captureRecordId":"c9b655c1-241f-42ca-9a1a-adb35d949250","speciesId":"study_spirit"}}
```

### POST /capture/status

作用：查询挑战状态与最近作答。

请求：{"challengeId":"${CHALLENGE_ID}"}

可能错误：40001、40101、40401。

示例：
```sh
curl -sS -X POST "$BASE/capture/status" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" --data "{\"challengeId\":\"${CHALLENGE_ID}\"}"
```

返回 200 · [真实响应](stage4/examples/status.json)：
```json
{"code":0,"message":"ok","data":{"challengeId":"e0b9d184-1b88-4d6f-9eeb-27a0e1f565ce","status":"CAPTURED","captureRecordId":"c9b655c1-241f-42ca-9a1a-adb35d949250","expiresAt":"2026-11-24T18:38:00.577213Z","lastAttempt":{"requestId":"d6cfc5d9-c1d4-461e-a2a2-bebfff436494","result":"CORRECT","submittedAt":"2026-11-24T18:33:00.703724Z"}}}
```

### GET /collection/summary

作用：查询已收物种数、全目录数和收录总只数。

请求：无请求体。

可能错误：40101。

示例：
```sh
curl -sS -X GET "$BASE/collection/summary" -H "Authorization: Bearer $TOKEN"
```

返回 200 · [真实响应](stage4/examples/summary.json)：
```json
{"code":0,"message":"ok","data":{"collectedSpeciesCount":1,"totalSpeciesCount":8,"captureCount":1}}
```

### GET /collection/dex

作用：按目录编号列出八种；零收录也返回名称、简介、立绘键。8 个 `imageKey` 各不相同，均等于 `speciesId`，如 `study_spirit`。客户端按 `assets/sprites/{imageKey}.png` 加载 256×256 透明 PNG，不再用占位图表示未解锁；是否解锁看 `count > 0`。旧版客户端如直接把 `imageKey` 当资源路径，需同步更新。

请求：无请求体。

可能错误：40101。

示例：
```sh
curl -sS -X GET "$BASE/collection/dex" -H "Authorization: Bearer $TOKEN"
```

返回 200 · [真实响应](stage4/examples/dex.json)：
```json
{"code":0,"message":"ok","data":{"collectedSpeciesCount":1,"totalSpeciesCount":8,"entries":[{"speciesId":"siege_lion","name":"攻城狮","catalogNumber":1,"description":"背着键盘穿过机房，专爱拆解程序的小谜题。","imageKey":"siege_lion","count":0,"firstCapturedAt":null},{"speciesId":"study_spirit","name":"自习精灵","catalogNumber":2,"description":"它守在图书馆入口，把一段段专心的时间收进沙漏。","imageKey":"study_spirit","count":1,"firstCapturedAt":"2026-12-14T09:40:19.565070Z"},{"speciesId":"ink_owl","name":"墨羽鸮","catalogNumber":3,"description":"它在阅览室的灯下校对引文，从不折书角。","imageKey":"ink_owl","count":0,"firstCapturedAt":null},{"speciesId":"fern_fox","name":"蕨尾狐","catalogNumber":4,"description":"尾巴卷成嫩蕨的形状，会沿着温室的阴影散步。","imageKey":"fern_fox","count":0,"firstCapturedAt":null},{"speciesId":"orbit_cat","name":"星轨猫","catalogNumber":5,"description":"在天文台的窗台上，它用尾尖描出星轨。","imageKey":"orbit_cat","count":0,"firstCapturedAt":null},{"speciesId":"wave_otter","name":"听波獭","catalogNumber":6,"description":"它伏在实验台边，用胡须感受音叉的振动。","imageKey":"wave_otter","count":0,"firstCapturedAt":null},{"speciesId":"prism_deer","name":"棱光鹿","catalogNumber":7,"description":"阳光穿过鹿角时，走廊的白墙上会出现彩带。","imageKey":"prism_deer","count":0,"firstCapturedAt":null},{"speciesId":"bridge_beaver","name":"筑桥狸","catalogNumber":8,"description":"它在模型工坊搭小桥，总要先试一试承重。","imageKey":"bridge_beaver","count":0,"firstCapturedAt":null}]}}
```

### GET /collection/bag

作用：仅列出已拥有的物种，按最近收录时间倒序。

请求：无请求体。

可能错误：40101。

示例：
```sh
curl -sS -X GET "$BASE/collection/bag" -H "Authorization: Bearer $TOKEN"
```

返回 200 · [真实响应](stage4/examples/bag.json)：
```json
{"code":0,"message":"ok","data":{"totalCount":1,"speciesCount":1,"entries":[{"speciesId":"study_spirit","name":"自习精灵","count":1,"latestCapturedAt":"2026-11-24T18:33:00.703724Z"}]}}
```

### GET /collection/stats

作用：多维度收录统计（周、区域、物种），三种口径各条目合计严格等于 summary 累计总数。

请求参数：`?by=week|region|species`（默认 week）。

可能错误：40101。

示例：
```sh
curl -sS -X GET "$BASE/collection/stats?by=region" -H "Authorization: Bearer $TOKEN"
```

返回 200 · [真实响应](stage4/examples/stats.json)：
```json
{"code":0,"message":"ok","data":{"by":"region","total":3,"items":[{"key":"library","label":"图书馆","count":2},{"key":"lake","label":"未名湖","count":1}]}}
```

### POST /study/tasks/{id}/end

作用：结束当前任务。

请求：{"requestId":"end-001"}

可能错误：40001、40101、40401。

示例：
```sh
curl -sS -X POST "$BASE/study/tasks/${TASK_ID}/end" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" --data '{"requestId":"end-001"}'
```

返回 200 · [真实响应](stage4/examples/end.json)：
```json
{"code":0,"message":"ok","data":{"taskId":"740582c4-5fff-4c4f-8ea4-393c76bb56a7","regionId":"library_entrance","status":"ENDED","pauseReason":null,"effectiveSeconds":2,"requiredSeconds":2,"spawnId":"04467119-54e0-3031-825b-5e59e7af16bc","serverTime":"2026-11-24T18:33:04.565119200Z","locationSource":"SIMULATED"}}
```

### GET /study/tasks/{id}/track

作用：查询任务完整轨迹点（按时间升序返回，标注有效/无效与状态，用于前端画折线回放）。

请求：无请求体。

可能错误：40101、40401。

示例：
```sh
curl -sS -X GET "$BASE/study/tasks/${TASK_ID}/track" -H "Authorization: Bearer $TOKEN"
```

返回 200 · [真实响应](stage4/examples/track.json)：
```json
{"code":0,"message":"ok","data":{"taskId":"740582c4-5fff-4c4f-8ea4-393c76bb56a7","points":[{"t":"2026-12-03T10:00:03Z","lat":39.991863,"lng":116.30988,"accuracy":12.0,"valid":true,"state":"DWELLING"}]}}
```

### POST /auth/logout

作用：撤销当前会话；请求体可为空或 {}。

请求：{}

可能错误：40001、40101、50301。

示例：
```sh
curl -sS -X POST "$BASE/auth/logout" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" --data '{}'
```

返回 200 · [真实响应](stage4/examples/logout.json)：
```json
{"code":0,"message":"ok","data":{}}
```

## 兼容与废弃

- 正式新增：`GET /capture/nearby`、`POST /capture/status`；旧的 `GET /capture/challenges/{challengeId}` 继续兼容，返回结构相同。
- `/api/v1/demo/*` 标为 `@Deprecated`，仅 dev 注册：sessions、state、explore、reset、capture/challenge、capture/answer。客户端不调用；其他 profile 返回 404。2026-12-10 后由团队确认删除，本次不提前删除。`/test/hello` 不受影响。

## 错误码

|HTTP|code|含义|
|---|---|---|
|400|40001|参数、JSON、坐标或范围无效|
|401|40101|凭据无效、未登录或会话不可用|
|403|40301|开发期模拟遭遇未开放|
|404|40401|接口、区域、任务、遭遇或挑战不存在；跨用户按不存在处理|
|409|40901|用户名已使用|
|409|40902|同一请求编号或采样编号对应不同内容|
|409|40903|自习状态不允许；捕获时表示遭遇已收录|
|409|40904|自习任务仍在冷却期|
|410|41001|挑战或遭遇已过期|
|503|50301|身份上下文或认证服务不可用|
|503|50302|题库不可用|
|500|50000|未预期服务端异常；不用于正常业务分支|


---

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

按上文[统一错误码表](#错误码)和每个路由的业务分支处理；不要仅凭 HTTP 200 或 message 判定成功。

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

## 4. 收藏、捕获、自习联调索引

字段和请求示例以上半部分逐路由清单为准。[M06 接口交接](stage4/handoff/api-contract-孙虹毅.md)含 15 份同一轮联调的响应。

- 收藏：`summary.collectedSpeciesCount == dex.collectedSpeciesCount == bag.speciesCount`（种）；`summary.captureCount == bag.totalCount == Σ dex.entries[].count == Σ bag.entries[].count`（只）。未收物种有图鉴条目但不在背包。统计按 week、region、species 查询。
- 捕获：正式查询使用 `POST /capture/status`；旧 GET 状态接口兼容。答题传新操作的唯一 requestId，重试同一操作复用原值；正确选项不下发。
- 自习：上传样本直接返回 taskId、status、spawnId、sampleAccepted、rejectionReason 等字段，并无嵌套的 task；`GET /study/tasks/current` 才返回 `data.task`。

## 7. 开发期辅助接口（仅 dev/test profile）

| 方法 | 路径 | 说明 |
|------|------|------|
| POST | `/api/v1/dev/spawns` | `{regionId, speciesId}` → `SpawnResponse {spawnId, regionId, speciesId, sourceType:"DEV_SIMULATED", expiresAt}` |

未认证返回 40101；身份有效但开发遭遇开关关闭时为 40301。旧 `/demo/*` 仅 dev 注册，不要与该接口混用。

## 8. 本地瓦片读取方式（给闫昕；2026-12-05 已预拉生效）

1. `scripts/prefetch_tiles.ps1` 把校园范围 zoom 15–18 的瓦片拉到仓库根 `tiles/{z}/{x}/{y}.png`（已存在的跳过，可断点续拉）。2026-12-05 已按 campus_points 外接框（GCJ-02，外扩 250m）预拉 **281 张 / 2.6 MB**，源为高德矢量 style=8（子域 1-4 轮换）。
2. 客户端读取：**优先 `FileTileProvider('tiles/{z}/{x}/{y}.png')`；本地缺失时回落网络请求。**
3. 效果验收：断网后已浏览区域地图仍显示，不白屏。

## 9. 未定项（等对应负责人）

- M06 的字段、错误码、固定题库及回归交接见 [M06 收尾交接](stage4/handoff/m06-final-孙虹毅.md)。
- 2026-12-14 复验：全新库迁移至 V9 通过。另用 `52d7b94` 构建的 V8 服务在独立 H2 文件库注册并收录自习精灵，再用本轮服务启动同一库，只执行 V9；原账号登录、收录数和首次收录时间不变。
- V5 内容已冻结；2026-12-05 胡豪完成双场景迁移验收：**空库**全新迁移至 V8 通过；**V1–V4 旧库**（Flyway target=4 冻结副本模拟团队旧开发库）启动自动升至 V8 通过，服务就绪。
- 瓦片源与校园范围常量已回填进 `scripts/prefetch_tiles.ps1` 默认参数（来源：闫昕 `features/map/tile_source.dart`、`core/geo/campus_points.dart`），客户端按本节方式读取。
