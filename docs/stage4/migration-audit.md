# 迁移审计表（胡豪，2026-12-16）

审计对象：`server/src/main/resources/db/migration/` 下 V1–V8（Flyway 11.7.2 + H2 2.3.232）。
方法：用 `mvn -DskipTests package` 产出的真实 jar 启动完整应用，迁移随启动自动执行；
历史表用 H2 Shell 独立读取（不经应用代码），原始输出归档在
[evidence/migration-audit/](evidence/migration-audit/)。

| # | 场景 | 方法 | 预期 | 实际 | 结论 |
|---|---|---|---|---|---|
| 1 | 空库 V1→V8 | 空库启动一次（端口 4191），读 `flyway_schema_history` | V1–V8 全部 success=TRUE | 8 条迁移 + 建表记录共 9 行，全部 TRUE，单次启动内完成 | ✅ 通过 |
| 2 | 旧库自动补 V6→V8 | 先以 `--spring.flyway.target=6` 建旧库（V1–V6，00:10:53），再正常启动（00:10:58） | 第二次启动自动补 V7、V8，V1–V6 不重跑 | `installed_on` 显示 V1–V6 在 00:10:53、V7/V8 在 00:10:58 追加，全部 success=TRUE | ✅ 通过 |
| 3 | 历史迁移未改写 | `git log --name-status` 审计迁移目录 | 每个迁移文件只新增（A）、无修改（M） | V1/V2/V3 于 5d39f98/e748e9f 新增，V4 e4a6ccb，V5 5afd1dd，V6/V7 7101969，V8 df3f0d7，均为一次性 A，无任何后续修改提交 | ✅ 通过 |

各迁移文件当前 SHA256 见 [evidence/migration-audit/migration-sha256.txt](evidence/migration-audit/migration-sha256.txt)，
供后续复核比对：任何对已应用迁移的改动都会改变哈希并被 Flyway 校验拒绝。

原始历史表导出：

- 空库：[history-empty.txt](evidence/migration-audit/history-empty.txt) —— 9 行（建表 + V1–V8），全部 TRUE
- 旧库升级后：[history-old-final.txt](evidence/migration-audit/history-old-final.txt) —— 同上，且 V7/V8 时间戳晚于 V1–V6 约 4.4 秒（两次独立启动）

一句话结论：空库可一次起到 V8，旧库停留在 V6 也能自动补到 V8，历史迁移自合入后未被改写，迁移链可放心交付。
