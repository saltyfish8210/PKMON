import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/layout/responsive_layout.dart';
import '../../core/tokens.dart';
import 'map_view.dart';
import 'tile_source.dart';

/// 点选回调：参数是**地图经纬度（GCJ-02）**。
///
/// 电脑点地图拿到的已经是地图坐标，不要再做 `gpsToMap()` 换算；
/// 只有手机 GPS 原始坐标进地图前才需要换算。
typedef MapPickCallback = void Function(double lat, double lng);

/// 测试注入的地图替身。
///
/// 参数依次是：BuildContext、点选回调、当前要画的标记（含「我在这里」）。
typedef MapScaffoldMapBuilder = Widget Function(
  BuildContext context,
  ValueChanged<LatLng> onTap,
  List<Marker> markers,
);

/// 真实地图容器：地图铺满 + 矢量/卫星切换 + 缩放/回中心 + 图例 + 点选。
///
/// 三档布局（见 `core/layout/responsive_layout.dart`）：
///   * >= 900：地图铺满，信息放右侧 320 侧栏；
///   * 600–900：地图铺满，信息放底部抽屉；
///   * < 600：全屏，信息放底部浮层卡片。
///
/// 给冉昕霖接定位订阅：
/// ```dart
/// MapScaffold(
///   onPickLocation: (lat, lng) => controller.setSimulatedLocation(lat, lng),
///   info: const NearbyPanel(),
/// )
/// ```
class MapScaffold extends StatefulWidget {
  const MapScaffold({
    super.key,
    this.controller,
    this.initialCenter,
    this.initialZoom = 16.5,
    this.myLocation,
    this.markers = const <Marker>[],
    this.trackPoints = const <LatLng>[],
    this.trackPolylines = const <Polyline>[],
    this.initialStyle = TileStyle.vector,
    this.showCampusPoints = true,
    this.onPickLocation,
    this.info,
    this.mapBuilder,
  });

  /// 外部控制器；不传时内部自己建一个，用于缩放与回中心。
  final MapViewController? controller;

  final LatLng? initialCenter;
  final double initialZoom;

  /// 外部传入的「我的位置」。为 null 时，点地图选中的位置即「我在这里」。
  final LatLng? myLocation;

  /// 额外标记（精灵等）。
  final List<Marker> markers;

  /// 兼容旧调用方的单条轨迹；[trackPolylines] 非空时以它为准。
  final List<LatLng> trackPoints;

  /// 分段轨迹（有效实线 / 无效虚线），轨迹回放页使用。
  final List<Polyline> trackPolylines;

  final TileStyle initialStyle;
  final bool showCampusPoints;

  /// 点地图回调，参数是 GCJ-02 地图经纬度。
  final MapPickCallback? onPickLocation;

  /// 信息面板内容；不传时显示默认的点选坐标卡片。
  final Widget? info;

  /// 测试用：替换真实 MapView，避免依赖瓦片网络。
  @visibleForTesting
  final MapScaffoldMapBuilder? mapBuilder;

  @override
  State<MapScaffold> createState() => _MapScaffoldState();
}

class _MapScaffoldState extends State<MapScaffold> {
  late final MapViewController _controller;
  late TileStyle _style;
  LatLng? _picked;

  LatLng? get _effectiveLocation => widget.myLocation ?? _picked;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? MapViewController();
    _style = widget.initialStyle;
  }

  void _handleTap(LatLng point) {
    setState(() => _picked = point);
    widget.onPickLocation?.call(point.latitude, point.longitude);
  }

  void _toggleStyle() {
    setState(() {
      _style = _style == TileStyle.vector
          ? TileStyle.satellite
          : TileStyle.vector;
    });
  }

  void _zoomIn() => _controller.zoomIn();

  void _zoomOut() => _controller.zoomOut();

  void _goToMyLocation() {
    _controller.moveTo(_effectiveLocation ?? campusCenter, zoom: 17);
  }

  @override
  Widget build(BuildContext context) {
    return ResponsivePanelLayout(
      contentBuilder: _buildMapLayer,
      panel: widget.info ??
          _DefaultInfoPanel(location: _effectiveLocation),
    );
  }

  Widget _buildMapLayer(BuildContext context, double panelInset) {
    final List<Marker> markers = _buildMarkers();
    final Widget map = widget.mapBuilder?.call(context, _handleTap, markers) ??
        MapView(
          controller: _controller,
          initialCenter: widget.initialCenter,
          initialZoom: widget.initialZoom,
          markers: markers,
          trackPoints: widget.trackPoints,
          trackPolylines: widget.trackPolylines,
          style: _style,
          onTap: _handleTap,
          showCampusPoints: widget.showCampusPoints,
        );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        map,
        Positioned.fill(
          child: SafeArea(
            minimum: const EdgeInsets.all(AppSpacing.mapControlMargin),
            child: Stack(
              children: <Widget>[
                Positioned(
                  top: 0,
                  right: 0,
                  child: _MapControlButton(
                    key: const Key('map-control-layer'),
                    icon: _style == TileStyle.vector
                        ? Icons.satellite_alt_outlined
                        : Icons.map_outlined,
                    tooltip:
                        _style == TileStyle.vector ? '切换卫星图' : '切换矢量图',
                    onPressed: _toggleStyle,
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: panelInset,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      _MapControlButton(
                        key: const Key('map-control-zoom-in'),
                        icon: Icons.add,
                        tooltip: '放大',
                        onPressed: _zoomIn,
                      ),
                      const SizedBox(height: AppSpacing.base * 2),
                      _MapControlButton(
                        key: const Key('map-control-zoom-out'),
                        icon: Icons.remove,
                        tooltip: '缩小',
                        onPressed: _zoomOut,
                      ),
                      const SizedBox(height: AppSpacing.base * 2),
                      _MapControlButton(
                        key: const Key('map-control-recenter'),
                        icon: Icons.my_location,
                        tooltip: '回到我的位置',
                        onPressed: _goToMyLocation,
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  bottom: panelInset,
                  child: _MapLegend(style: _style),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Marker> _buildMarkers() {
    final LatLng? location = _effectiveLocation;
    return <Marker>[
      ...widget.markers,
      if (location != null)
        Marker(
          point: location,
          width: 100,
          height: 78,
          // 让标记底部的小尖角正好落在坐标点上。
          alignment: Alignment.topCenter,
          child: const _MeHereMarker(),
        ),
    ];
  }
}

/// 圆形浮起的地图按钮，热区 48×48（>= 手册要求的 44）。
class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: AppSpacing.iconHitTarget,
      height: AppSpacing.iconHitTarget,
      child: Material(
        color: AppColors.surface,
        elevation: 3,
        borderRadius: BorderRadius.circular(AppRadius.button),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.button),
          onTap: onPressed,
          child: Tooltip(
            message: tooltip,
            child: Icon(icon, size: 22, color: AppColors.primary),
          ),
        ),
      ),
    );
  }
}

/// 左下角图例：精灵 / 我 / 轨迹三色，另附底图署名。
class _MapLegend extends StatelessWidget {
  const _MapLegend({required this.style});

  final TileStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _LegendRow(color: AppColors.accent, label: '精灵'),
          const SizedBox(height: 4),
          const _LegendRow(color: AppColors.primary, label: '我'),
          const SizedBox(height: 4),
          const _LegendRow(color: AppColors.track, label: '轨迹', line: true),
          const SizedBox(height: 5),
          Text(
            '底图 ${attributionFor(style)}',
            style: const TextStyle(
              fontSize: 9,
              color: AppColors.secondaryText,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    this.line = false,
  });

  final Color color;
  final String label;
  final bool line;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: line ? 14 : 9,
          height: line ? 3 : 9,
          decoration: BoxDecoration(
            color: color,
            shape: line ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: line ? BorderRadius.circular(2) : null,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: AppColors.text,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// 「我在这里」：标签 + 小人圆点 + 指向坐标的尖角。
class _MeHereMarker extends StatelessWidget {
  const _MeHereMarker();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: AppColors.primary),
          ),
          child: const Text(
            '我在这里',
            style: TextStyle(
              fontSize: 10,
              height: 1.2,
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 6,
              ),
            ],
          ),
          child: const Icon(
            Icons.directions_walk,
            size: 20,
            color: Colors.white,
          ),
        ),
        CustomPaint(
          size: const Size(12, 8),
          painter: _MarkerTipPainter(color: AppColors.primary),
        ),
      ],
    );
  }
}

class _MarkerTipPainter extends CustomPainter {
  const _MarkerTipPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ui.Path path = ui.Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_MarkerTipPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 未传 `info` 时的默认信息卡片，让组件可独立演示。
class _DefaultInfoPanel extends StatelessWidget {
  const _DefaultInfoPanel({this.location});

  final LatLng? location;

  @override
  Widget build(BuildContext context) {
    final LatLng? p = location;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Text(
          '地图点选',
          style: TextStyle(
            fontSize: AppFontSizes.body,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: AppSpacing.base * 2),
        Text(
          p == null
              ? '点一下地图，试试能不能拿到坐标。'
              : '你点的位置：${p.latitude.toStringAsFixed(6)}, '
                  '${p.longitude.toStringAsFixed(6)}',
          style: const TextStyle(
            fontSize: AppFontSizes.secondary,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: AppSpacing.base),
        const Text(
          '经纬度已是 GCJ-02 地图坐标，直接交给定位订阅即可，不要再换算。',
          style: TextStyle(
            fontSize: AppFontSizes.secondary,
            color: AppColors.secondaryText,
          ),
        ),
      ],
    );
  }
}
