-- V8 修正遗留演示区域 library_entrance 的中心坐标
-- 背景：V2 建表时该区域中心是候选占位值（39.9042, 116.4074），离真实校园约 10 公里，
--       导致 /capture/nearby 按真实校园坐标查询时永远查不到精灵。
-- 现改为真实图书馆坐标（与 V6 的 library 区域一致，取自 client/lib/core/geo/campus_points.dart）。

UPDATE regions
SET center_latitude = 39.991863,
    center_longitude = 116.309880,
    enter_radius_meters = 80.0,
    exit_radius_meters = 100.0
WHERE region_id = 'library_entrance';
