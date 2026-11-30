-- V6 真实校园区域配置：补齐 5 个真实校园地点
-- 坐标依据：client/lib/core/geo/campus_points.dart（闫昕交付，GCJ-02 地图经纬度）

INSERT INTO regions (region_id, center_latitude, center_longitude, enter_radius_meters, exit_radius_meters, enabled, coordinate_system)
VALUES
    ('library', 39.991863, 116.309880, 80.0, 100.0, TRUE, 'GCJ02'),
    ('lake', 39.994330, 116.308210, 80.0, 100.0, TRUE, 'GCJ02'),
    ('dorm', 40.003065, 116.305994, 80.0, 100.0, TRUE, 'GCJ02'),
    ('east_gate', 39.992062, 116.315830, 80.0, 100.0, TRUE, 'GCJ02'),
    ('boya_tower', 39.993917, 116.311881, 80.0, 100.0, TRUE, 'GCJ02');
