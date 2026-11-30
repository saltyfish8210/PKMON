# 真实区域与围栏判定交接（董欣毓 → 闫昕、李宗晏）

**交付日期**：2026-11-29  
**代码位置**：分支 `feature/dongxinyu-stage4`  
**依赖迁移**：Flyway `V6__seed_campus_regions.sql`、`V7__region_events.sql`  

## 一、给你什么

| 内容 | 位置 / 约定 |
|---|---|
| 5 个真实校园区域 | `regions` 表，包含 `library`（图书馆）、`lake`（未名湖）、`dorm`（宿舍区）、`east_gate`（东门）、`boya_tower`（博雅塔） |
| 动态区域读取 | `RegionRepository` 与 `DwellEvaluator`：由代码硬编码常量改为每次判定从数据库读取区域配置 |
| 缓冲带与容错 | 进入半径 80m，退出半径 100m；第一次越界（80m~100m）保持累加，第一次超出退出半径只记录不暂停，**连续第二次超出才进入 PAUSED(OUTSIDE)** |
| 越界事件落库 | 新建 `region_events` 表，记录进出状态机事件（`ENTER` / `EXIT`） |

## 二、怎么用

```bash
# 1. 启动服务（自动执行 V6 与 V7 迁移）
mvn test -Dtest=DwellEvaluatorTest,JdbcTaskRepositoryTest

# 2. 发送图书馆真实坐标（GCJ-02）
curl -X POST http://127.0.0.1:4191/api/v1/study/tasks/{taskId}/samples \
  -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" \
  -d '{"sampleId":"s-1","latitude":39.991865,"longitude":116.309882,"accuracyMeters":10.0,"sampledAt":"2026-11-29T10:00:00Z","coordinateSystem":"GCJ02","source":"GPS"}'
```

## 三、给闫昕（真实样本回放）
- 坐标使用 GCJ-02 地图经纬度，表内与上报保持一致，不需要重复换算。
- 图书馆门口（39.991863, 116.309880）连续 2 条合格样本确认 `DWELLING` 开始计时。
- 走到未名湖（39.994330, 116.308210）距图书馆约 308 米，连续 2 条样本判定 `PAUSED(OUTSIDE)`。

## 四、给李宗晏（回归测试与报告）
- 原有 8 项边界测试全部保持通过。
- 越界事件自动落入 `region_events` 表，通过 `JdbcTaskRepository.findEventsByTaskId(taskId)` 查询。
