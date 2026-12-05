import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/geo/campus_points.dart';
import '../../core/tokens.dart';
import 'tile_source.dart';

/// 真实校园地图组件。
///
/// 给其他页面用的公开能力只有三类：
///   * 显示：中心点、缩放级别、要画的标记、轨迹；
///   * 交互：点一下地图，回调告诉你点到的经纬度（已经是地图经纬度，不要再换算）；
///   * 控制：`MapViewController` 提供 moveTo / 回到校园中心。
class MapView extends StatefulWidget {
  const MapView({
    super.key,
    this.controller,
    this.initialCenter,
    this.initialZoom = 16.5,
    this.markers = const <Marker>[],
    this.trackPoints = const <LatLng>[],
    this.trackPolylines = const <Polyline>[],
    this.myLocation,
    this.style = TileStyle.vector,
    this.onTap,
    this.showCampusPoints = true,
  });

  final MapViewController? controller;

  /// 初始中心，默认北大校园中心。
  final LatLng? initialCenter;
  final double initialZoom;

  /// 额外标记（精灵、我的位置等由调用方传入）。
  final List<Marker> markers;

  /// 兼容旧调用方的单条轨迹；[trackPolylines] 非空时以它为准。
  final List<LatLng> trackPoints;

  /// 分段轨迹：轨迹回放页用它分别画有效实线 / 无效虚线。
  final List<Polyline> trackPolylines;

  final LatLng? myLocation;
  final TileStyle style;

  /// 点地图回调：参数是地图经纬度。
  final void Function(LatLng point)? onTap;

  /// 是否画出内置的校园地点标记（图书馆、未名湖、宿舍区、东门、博雅塔）。
  final bool showCampusPoints;

  @override
  State<MapView> createState() => MapViewState();
}

/// 外部控制器：让页面能"回到校园中心"或"飞到某个地点"。
class MapViewController {
  MapViewState? _state;

  void _attach(MapViewState state) => _state = state;
  void _detach(MapViewState state) {
    if (identical(_state, state)) _state = null;
  }

  /// 移动到某个经纬度。
  void moveTo(LatLng point, {double zoom = 17}) => _state?.moveTo(point, zoom);

  /// 回到校园中心。
  void resetToCampus() => _state?.moveTo(campusCenter, 16.5);

  /// 放大一级（地图未就绪时安全跳过）。
  void zoomIn({double step = 1}) => _state?.zoomBy(step);

  /// 缩小一级（地图未就绪时安全跳过）。
  void zoomOut({double step = 1}) => _state?.zoomBy(-step);

  /// 当前缩放级别；地图未就绪时为 null。
  double? get currentZoom => _state?.currentZoom;
}

/// 校园中心（地图经纬度）。
const LatLng campusCenter = LatLng(39.9955, 116.3100);

class MapViewState extends State<MapView> {
  final MapController _map = MapController();

  /// `flutter_map` 在 `onMapReady` 之前访问 camera 会抛异常，
  /// 所有控制器方法都先过这一关。
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    widget.controller?._attach(this);
  }

  @override
  void dispose() {
    widget.controller?._detach(this);
    super.dispose();
  }

  void moveTo(LatLng point, double zoom) {
    if (!_ready) return;
    _map.move(point, zoom);
  }

  /// 在当前中心上加减缩放级别，夹在 MapOptions 的 14–19 之间。
  void zoomBy(double delta) {
    if (!_ready) return;
    final MapCamera camera = _map.camera;
    final double zoom = (camera.zoom + delta).clamp(14.0, 19.0).toDouble();
    if (zoom == camera.zoom) return;
    _map.move(camera.center, zoom);
  }

  /// 地图就绪后才可读；否则返回 null。
  double? get currentZoom => _ready ? _map.camera.zoom : null;

  @override
  Widget build(BuildContext context) {
    final center = widget.initialCenter ?? campusCenter;
    final campusMarkers = widget.showCampusPoints
        ? campusPoints
            .map(
              (p) => Marker(
                point: p.position,
                width: 120,
                height: 46,
                child: _CampusLabel(name: p.name),
              ),
            )
            .toList()
        : const <Marker>[];

    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: center,
        initialZoom: widget.initialZoom,
        minZoom: 14,
        maxZoom: 19,
        onMapReady: () => _ready = true,
        onTap: (tapPosition, point) => widget.onTap?.call(point),
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: <Widget>[
        TileLayer(
          urlTemplate: tileUrlFor(widget.style),
          subdomains: subdomainsFor(widget.style),
          userAgentPackageName: 'edu.pkmon.app',
          tileProvider: NetworkTileProvider(),
        ),
        if (widget.trackPoints.length > 1 || widget.trackPolylines.isNotEmpty)
          PolylineLayer(
            polylines: <Polyline>[
              if (widget.trackPolylines.isEmpty)
                Polyline(
                  points: widget.trackPoints,
                  strokeWidth: 4,
                  color: AppColors.track.withValues(alpha: 0.85),
                ),
              ...widget.trackPolylines,
            ],
          ),
        MarkerLayer(markers: campusMarkers),
        if (widget.markers.isNotEmpty) MarkerLayer(markers: widget.markers),
        if (widget.myLocation != null)
          MarkerLayer(
            markers: <Marker>[
              Marker(
                point: widget.myLocation!,
                width: 40,
                height: 40,
                child: const _MyLocationDot(),
              ),
            ],
          ),
        RichAttributionWidget(
          attributions: <SourceAttribution>[
            TextSourceAttribution(attributionFor(widget.style)),
          ],
        ),
      ],
    );
  }
}

class _CampusLabel extends StatelessWidget {
  const _CampusLabel({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF2C7A6B),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white, width: 1.5),
          ),
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: const TextStyle(
              fontSize: 12,
              height: 1.1,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Container(width: 2, height: 6, color: const Color(0xFF2C7A6B)),
      ],
    );
  }
}

class _MyLocationDot extends StatelessWidget {
  const _MyLocationDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withValues(alpha: 0.18),
        border: Border.all(color: Colors.white, width: 2),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 14,
        height: 14,
        decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
      ),
    );
  }
}
