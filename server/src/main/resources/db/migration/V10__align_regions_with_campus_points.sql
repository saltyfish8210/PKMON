-- V10 区域数据对齐：5 个真实校园区域的进入/退出半径与 campus_points.dart 逐条一致
-- 依据：client/lib/core/geo/campus_points.dart（2026-11-25 取点，GCJ-02）
-- 背景（12-15 最终轮任务单，董欣毓）：
--   V6 的 5 个区域中心坐标（center_latitude / center_longitude）已与 campus_points.dart 完全一致
--   （逐条比对：library 39.991863,116.309880 / lake 39.994330,116.308210 /
--    dorm 40.003065,116.305994 / east_gate 39.992062,116.315830 /
--    boya_tower 39.993917,116.311881，经纬度 5/5 一致）；
--   但 V6 把所有区域的 enter_radius_meters 统一写成了 80，与 campus_points.dart 中
--   每个地点的 radius（进入半径）不一致：lake 120、dorm 150、east_gate 60、boya_tower 60。
--   本迁移按 dart 文件逐条修正进入半径；退出半径按原有滞后约定（exit = enter + 20）同步调整，
--   保持约束 exit_radius_meters >= enter_radius_meters（见 V2 列注释与 Region / DwellRules 校验）。
--   library 已是 80 / 100，无需变更。
-- 说明：已应用的 V6 不改写，按迁移追加修正（V10，V9 已被题库审校占用）。

UPDATE regions SET enter_radius_meters = 120.0, exit_radius_meters = 140.0 WHERE region_id = 'lake';
UPDATE regions SET enter_radius_meters = 150.0, exit_radius_meters = 170.0 WHERE region_id = 'dorm';
UPDATE regions SET enter_radius_meters = 60.0,  exit_radius_meters = 80.0  WHERE region_id = 'east_gate';
UPDATE regions SET enter_radius_meters = 60.0,  exit_radius_meters = 80.0  WHERE region_id = 'boya_tower';
