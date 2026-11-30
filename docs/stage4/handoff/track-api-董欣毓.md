# 轨迹与统计接口交接（董欣毓 → 冉昕霖、余星晨）

**交付日期**：2026-11-30  
**代码位置**：分支 `feature/dongxinyu-stage4`  
**样例数据**：`docs/stage4/examples/track.json`、`docs/stage4/examples/stats.json`、`docs/stage4/handoff/mocks/track.json`  

## 一、给你什么

| 接口 | 方法 | 返回说明 | 接收方与用途 |
|---|---|---|---|
| `/study/tasks/{taskId}/track` | `GET` | 任务全部采样点（按时间升序），包含 `t`, `lat`, `lng`, `accuracy`, `valid`, `state` | 给冉昕霖：前端轨迹连线与回放，`valid=false` 浅色绘制 |
| `/collection/stats?by={week\|region\|species}` | `GET` | 三种维度的收录数统计（`week` 最近8周、`region` 区域分布、`species` 物种次数） | 给冉昕霖、余星晨：统计页柱状图、图鉴同源展示 |

## 二、怎么用

```bash
# 1. 查询轨迹
curl -sS -X GET "http://127.0.0.1:4191/api/v1/study/tasks/{taskId}/track" \
  -H "Authorization: Bearer $TOKEN"

# 2. 查询区域统计
curl -sS -X GET "http://127.0.0.1:4191/api/v1/collection/stats?by=region" \
  -H "Authorization: Bearer $TOKEN"
```

## 三、返回格式与口径

### 1. 轨迹接口返回（字段已锁定，不可随意变更）
```json
{
  "code": 0,
  "data": {
    "taskId": "740582c4-5fff-4c4f-8ea4-393c76bb56a7",
    "points": [
      {
        "t": "2026-12-03T10:00:03Z",
        "lat": 39.991863,
        "lng": 116.309880,
        "accuracy": 12.0,
        "valid": true,
        "state": "DWELLING"
      },
      {
        "t": "2026-12-03T10:00:06Z",
        "lat": 39.991880,
        "lng": 116.309900,
        "accuracy": 68.0,
        "valid": false,
        "state": "DWELLING"
      }
    ]
  }
}
```
- **无效样本判断**：精度 > 50 米或点落在区域外。无效点同样返回，前端在地图上用浅色连接。

### 2. 统计接口硬约束
- `by=week`：固定返回最近 8 周每周数量。
- `by=region`：返回各校园区域收录数量。
- `by=species`：返回各物种收录数量。
- **一致性保证**：三种口径各条目 count 之和，严格等于 `/api/v1/collection/summary` 的累计总数，已有单元测试（`TC-D06`）强卡此规则。
