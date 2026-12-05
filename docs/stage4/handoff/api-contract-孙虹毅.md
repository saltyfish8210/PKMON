# M06 接口交接：账号、自习、捕获、收藏

**给谁：** 冉昕霖、李宗晏、闫昕。**补交日期：** 2026-12-05（原定 11-27 晚）。11-25 的实现与接口手册在提交 `5afd1dd`；本页补齐团队约定的交接入口。

[接口手册（参数、错误码、逐接口 curl）](../../api.md) · [8 物种 / 30 题及答案](../test-dataset.md) · [附近精灵 mock](nearby-mock-孙虹毅.md)

## 怎么用

1. 按接口手册启动本地 dev 服务（临时 H2 库，驻留阈值 2 秒）。
2. 仓库根目录运行 `python scripts/stage4_smoke.py`；它通过 curl 完成注册 → 登录 → 自习 → 采样 → 捕获 → 收藏 → 注销。
3. 不启动服务也可直接读取下表的 15 份 JSON。它们来自同一次 12-05 联调，令牌已撤销并脱敏；样例 ID 不是线上凭据。

|相对路径（统一前缀 /api/v1）|真实响应|
|---|---|
|POST /auth/register|[auth-register.json](examples/auth-register.json)|
|POST /auth/login|[auth-login.json](examples/auth-login.json)|
|GET /users/me|[users-me.json](examples/users-me.json)|
|POST /auth/logout|[auth-logout.json](examples/auth-logout.json)|
|POST /study/tasks|[study-tasks.json](examples/study-tasks.json)|
|POST /study/tasks/{id}/samples|[study-tasks-samples.json](examples/study-tasks-samples.json)|
|GET /study/tasks/current|[study-tasks-current.json](examples/study-tasks-current.json)|
|POST /study/tasks/{id}/end|[study-tasks-end.json](examples/study-tasks-end.json)|
|GET /capture/nearby|[capture-nearby.json](examples/capture-nearby.json)|
|POST /capture/challenge|[capture-challenge.json](examples/capture-challenge.json)|
|POST /capture/answer|[capture-answer.json](examples/capture-answer.json)|
|POST /capture/status|[capture-status.json](examples/capture-status.json)|
|GET /collection/summary|[collection-summary.json](examples/collection-summary.json)|
|GET /collection/dex|[collection-dex.json](examples/collection-dex.json)|
|GET /collection/bag|[collection-bag.json](examples/collection-bag.json)|

**验收标准：** 15 个接口冒烟通过；同账号捕获后 summary、dex、bag 的种类与只数分别一致；重复提交不重复收录，连续十次新挑战不重复出题。以上已在 V1–V8 迁移的隔离库复验。
