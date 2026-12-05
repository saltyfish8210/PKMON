# M06 收尾交接｜孙虹毅 → 李宗晏、冉昕霖、余星晨、闫昕

**实际验证日期：2026-12-05。** 提前完成 12-06 固定数据、12-07 接口复核与 12-08 接口层联调；不是未来日期的线上或真机验收。基于 main 的 PR #16（06b629f）复验，测试使用本机 dev + 独立 H2 内存库、模拟定位、3 秒驻留。

|交给谁|拿什么|怎么验收|
|---|---|---|
|李宗晏（E2E）|[逐题答案](../test-dataset.md) · [机读数据](../../../server/src/main/resources/catalog/stage4.json) · [e2e 脚本](../evidence/e2e_flow.py)|目录 Git blob 为 f2916cbfa7081654172ebc6a60f37caf235c2109；8 物种、30 道题。脚本直接从目录按 questionId 取答案；数据库与内存逐项一致，交接表的 30 行题干、选项、答案已核对。|
|冉昕霖、闫昕（客户端/集成）|[接口与错误码](../../api.md) · [真实返回](api-contract-孙虹毅.md)|图鉴含全部 8 种，按 entries[].count 计数；背包按物种聚合，用 totalCount 表示只数。POST /capture/status 与旧 GET 状态查询经实测相同。|
|余星晨（地图）|[附近 mock、图标、GCJ02 坐标](nearby-mock-孙虹毅.md)|半径 200 米；外圈、其他账号和已捕获遭遇不出现。入口使用 V8 坐标，不要复用第三阶段候选中心。|

## 从空库复验

在 server 目录运行以下两条命令（JDK 17+、Maven）；先确认 4191 端口空闲，服务只监听本机。

```sh
mvn -q package
java -jar target/pkmon-server-0.1.0.jar --server.port=4191 --spring.profiles.active=dev --spring.datasource.url=jdbc:h2:mem:m06final --pkmon.study.rules.required-seconds=3
```

另开终端，在仓库根目录依次运行；Python 3 与 curl 需在 PATH：

```sh
python scripts/stage4_smoke.py
python docs/stage4/evidence/e2e_flow.py
python docs/stage4/evidence/v19_acceptance.py
```

|实际运行|结果|
|---|---|
|服务端 Maven 全量|128 通过，0 失败、0 错误、0 跳过；包括空库 V1–V8、题库一致、收藏按账号隔离、dev/默认 profile 路由。|
|M06 冒烟|15 个接口，通过；同题重开与作答重试幂等；11 次新挑战滚动十题不重复。额外验证兼容状态查询，以及 HTTP/业务码 400/40001、401/40101、404/40401、409/40903。|
|团队 e2e|同一临时库连续两轮，每轮 6/6；避免只在首次清库后才能通过。|
|综合验收脚本|10/10；涵盖三维统计、轨迹与收藏口径。本次使用当前源码构建的服务，不代表重新发布了 v19/v20 包。|

## 本轮修正与边界

- e2e 的随机用户名原为 25 字符，超出账号上限；样本坐标仍用 V2 占位值，固定答题请求号也不能跨运行复用。已修正并移除令牌片段日志。
- 去掉接口手册后半段与真实 DTO 冲突的旧版字段表；测试不再把图鉴当作仅已收、背包当作逐只记录。V8 修正了区域中心，没有改生产接口或题目。
- 登录、采样、附近、捕获、统计均属接口层实测；未验收真机 GPS、未代替队友签收、未部署。/demo/* 仍只在 dev 注册；12-10 之后由团队确认再删除，本次不提前移除兼容路由。
- 如出现新缺陷，请在 GitHub issue 或 PR 提及 utq117 / 孙虹毅 / M06，附复现命令、路由、HTTP 状态、业务码、基线 SHA；不要粘贴 token 或密码。
