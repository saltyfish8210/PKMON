import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/geo/campus_points.dart';
import '../../core/tokens.dart';
import 'map_scaffold.dart';
import 'map_view.dart';

/// 真实地图开发演示页：验证底图、控件、三档布局与点选坐标。
///
/// 用途：
///   * 余星晨手册 3-1 的三档布局截图；
///   * 3-2 的地图容器与控件验收；
///   * 点地图拿坐标 + 「我在这里」标记。
///
/// 路由 `/#/map-demo`，不需要登录，方便单独验收。
class MapDemoPage extends StatefulWidget {
  const MapDemoPage({super.key});

  @override
  State<MapDemoPage> createState() => _MapDemoPageState();
}

class _MapDemoPageState extends State<MapDemoPage> {
  final MapViewController _controller = MapViewController();
  LatLng? _picked;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('真实地图（开发演示）'),
        actions: <Widget>[
          // 保留闫昕交接文档里的验收项：回到校园中心。
          IconButton(
            tooltip: '回到校园中心',
            icon: const Icon(Icons.home_work_outlined),
            onPressed: () => _controller.resetToCampus(),
          ),
        ],
      ),
      body: MapScaffold(
        controller: _controller,
        myLocation: _picked,
        info: _buildInfoPanel(),
        onPickLocation: (double lat, double lng) {
          setState(() => _picked = LatLng(lat, lng));
        },
      ),
    );
  }

  Widget _buildInfoPanel() {
    final LatLng? p = _picked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          p == null
              ? '点一下地图，试试能不能拿到坐标'
              : '你点的位置：${p.latitude.toStringAsFixed(6)}, '
                  '${p.longitude.toStringAsFixed(6)}',
          style: const TextStyle(
            fontSize: AppFontSizes.body,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: AppSpacing.base * 1.5),
        Text(
          p == null
              ? '地图经纬度（GCJ-02），点哪里就显示哪里；手机 GPS 需要先 gpsToMap() 换算。'
              : _nearestHint(p),
          style: const TextStyle(
            fontSize: AppFontSizes.secondary,
            color: AppColors.secondaryText,
          ),
        ),
      ],
    );
  }

  String _nearestHint(LatLng p) {
    CampusPoint? best;
    var bestMeters = double.infinity;
    for (final c in campusPoints) {
      final d = _distanceMeters(p, c.position);
      if (d < bestMeters) {
        bestMeters = d;
        best = c;
      }
    }
    if (best == null) return '校园地点数据未加载';
    return '离「${best.name}」约 ${bestMeters.toStringAsFixed(0)} 米'
        '（判定半径 ${best.radius.toStringAsFixed(0)} 米）';
  }

  /// 两点间距离（米），球面近似，校园尺度足够。
  double _distanceMeters(LatLng a, LatLng b) {
    const earthRadius = 6371000.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
    final dLng = (b.longitude - a.longitude) * math.pi / 180.0;
    final lat1 = a.latitude * math.pi / 180.0;
    final lat2 = b.latitude * math.pi / 180.0;
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * earthRadius * math.asin(math.sqrt(h));
  }
}
