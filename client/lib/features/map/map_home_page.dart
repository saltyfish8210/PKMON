import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/api/api_client.dart';
import '../../core/tokens.dart';
import '../../data/api/capture_api.dart';
import '../../data/api/collection_api.dart';
import '../capture/capture_controller.dart';
import '../capture/capture_page.dart' as capture;
import '../collection/collection_state.dart';
import 'map_scaffold.dart';
import 'nearby_spirits.dart';
import 'spirit_card.dart';
import 'spirit_marker.dart';

/// 真实地图主页：地图 + 附近精灵 + 「我在这里」+ 精灵卡片。
///
/// 这是第二次迭代把"真实底图"接进主流程的一版：
///   * 底图来自 [MapScaffold]（高德瓦片，GCJ-02）；
///   * 精灵位置来自 `GET /api/v1/capture/nearby`（服务端返回区域中心坐标）；
///   * 点精灵标记 → 弹出卡片 → 点「遇见」走真实答题接口；
///   * 从答题页返回后只补刷附近列表，地图中心/缩放/「我在这里」都保留。
class MapHomePage extends StatefulWidget {
  const MapHomePage({
    super.key,
    required this.client,
    this.collectionState,
    this.initialCenter,
    this.mapBuilder,
  });

  final ApiClient client;

  /// 外壳的收藏共享状态；传入后答对即刷新它，四个页签一起变（12-03）。
  final CollectionState? collectionState;

  /// 初始中心；不传时按第一个校园地点（图书馆）。
  final LatLng? initialCenter;

  /// 仅供测试：替换真实地图，避免依赖瓦片网络。
  @visibleForTesting
  final MapScaffoldMapBuilder? mapBuilder;

  @override
  State<MapHomePage> createState() => _MapHomePageState();
}

class _MapHomePageState extends State<MapHomePage> {
  static const LatLng _library = LatLng(39.991863, 116.309880);

  final ScrollController _panelScroll = ScrollController();

  LatLng? _myLocation;
  List<NearbySpirit> _spirits = const <NearbySpirit>[];
  NearbySpirit? _selected;
  bool _loading = false;
  String? _error;

  LatLng get _center => _myLocation ?? widget.initialCenter ?? _library;

  @override
  void initState() {
    super.initState();
    _loadNearby();
  }

  @override
  void dispose() {
    _panelScroll.dispose();
    super.dispose();
  }

  Future<void> _loadNearby({LatLng? around}) async {
    final center = around ?? _center;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.client.get(
        '/capture/nearby?${nearbyQuery(center.latitude, center.longitude)}',
      );
      final wrapped = data.containsKey('data')
          ? data
          : <String, dynamic>{'code': 0, 'data': data};
      final list = parseNearbySpirits(jsonEncode(wrapped));
      if (!mounted) return;
      setState(() {
        _spirits = list;
        _loading = false;
        // 卡片跟着最新一份数据走：同一遭遇刷新距离；已捕获/已过期的遭遇
        // 不在新列表里，卡片收起。
        final selected = _selected;
        if (selected != null) {
          NearbySpirit? next;
          for (final item in list) {
            if (item.spawnId == selected.spawnId) {
              next = item;
              break;
            }
          }
          _selected = next;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '附近精灵加载失败：$e';
      });
    }
  }

  Future<void> _openCapture(NearbySpirit spirit) async {
    final controller = CaptureController(
      captureApi: HttpCaptureApi(widget.client),
      collectionApi: HttpCollectionApi(widget.client),
      collectionState: widget.collectionState,
    );
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => capture.CapturePage(
          spawnId: spirit.spawnId,
          controller: controller,
          returnLabel: '返回地图',
        ),
      ),
    );
    controller.dispose();
    if (!mounted) return;
    // 看完答题页回来：收起卡片，刷新附近列表；地图中心/缩放/「我在这里」
    // 都由本页 State 保留，不会重置。
    setState(() => _selected = null);
    await _loadNearby();
  }

  void _selectSpirit(NearbySpirit spirit) {
    setState(() => _selected = spirit);
    // 卡片插在列表顶部；如果用户之前把面板滚下去了，先回到顶部，
    // 否则点地图上的标记看起来像「没反应」。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_panelScroll.hasClients) {
        _panelScroll.jumpTo(0);
      }
    });
  }

  /// 编号优先取图鉴共享状态里的 catalogNumber，拿不到时退回物种 ID。
  int? _catalogNumberFor(String speciesId) {
    final entries = widget.collectionState?.dex?.entries;
    if (entries == null) return null;
    for (final entry in entries) {
      if (entry.speciesId == speciesId && entry.catalogNumber > 0) {
        return entry.catalogNumber;
      }
    }
    return null;
  }

  List<Marker> _buildSpiritMarkers() {
    // 同一区域的多个遭遇共享同一个区域中心坐标，直接画会完全重叠；
    // 这里按出现顺序做一点偏移，保证每只都点得到（偏移量约 20-40 米，不影响判定）。
    final used = <String, int>{};
    LatLng offsetFor(LatLng p) {
      final key =
          '${p.latitude.toStringAsFixed(6)},${p.longitude.toStringAsFixed(6)}';
      final n = used[key] ?? 0;
      used[key] = n + 1;
      if (n == 0) return p;
      const step = 0.00028;
      return LatLng(
        p.latitude + step * (n % 2 == 1 ? 1 : -1) * ((n + 1) ~/ 2),
        p.longitude + step * (n % 2 == 0 ? 1 : -1) * (n ~/ 2 + 1),
      );
    }

    return _spirits
        .map(
          (s) => Marker(
            point: offsetFor(s.position),
            width: 48,
            height: 54,
            // 顶部对齐：让底部的小尖角正好落在坐标点上。
            alignment: Alignment.topCenter,
            child: SpiritMarker(
              key: Key('spirit-marker-${s.spawnId}'),
              spirit: s,
              onTap: () => _selectSpirit(s),
            ),
          ),
        )
        .toList(growable: false);
  }

  Widget _infoPanel(BuildContext context) {
    final state = widget.collectionState;
    if (state == null) return _buildInfoPanel(context);
    // 图鉴编号来自共享状态；外壳启动时的刷新可能比地图像素晚到，
    // 这里订阅一次，dex 到位后卡片自己补上编号。
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => _buildInfoPanel(context),
    );
  }

  Widget _buildInfoPanel(BuildContext context) {
    final selected = _selected;
    return ListView(
      controller: _panelScroll,
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      children: <Widget>[
        if (selected != null) ...<Widget>[
          SpiritCard(
            spirit: selected,
            catalogNumber: _catalogNumberFor(selected.speciesId),
            onEncounter: () => _openCapture(selected),
            onClose: () => setState(() => _selected = null),
          ),
          const SizedBox(height: 8),
        ],
        Card(
          key: const Key('nearby-list-card'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.place_outlined, size: 18),
                    const SizedBox(width: 6),
                    const Text(
                      '附近精灵',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    if (_loading)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    IconButton(
                      tooltip: '刷新',
                      icon: const Icon(Icons.refresh, size: 18),
                      onPressed: () => _loadNearby(),
                    ),
                  ],
                ),
                if (_error != null)
                  Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.redAccent,
                    ),
                  )
                else if (_spirits.isEmpty)
                  const Text(
                    '附近 200 米内没有精灵，试着换个位置或先触发一次遭遇。',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.secondaryText,
                    ),
                  )
                else
                  ..._spirits.map(
                    (s) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Image.asset(
                        s.assetPath,
                        width: 32,
                        height: 32,
                        errorBuilder: (context, error, stack) =>
                            const Icon(Icons.catching_pokemon, size: 28),
                      ),
                      title: Text(s.name),
                      subtitle: Text(
                        '${s.regionName} · 距你 ${s.distanceMeters} 米',
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () => _selectSpirit(s),
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  _myLocation == null
                      ? '点地图任意位置，把"我"放到那里'
                      : '我在这里：${_myLocation!.latitude.toStringAsFixed(5)}, ${_myLocation!.longitude.toStringAsFixed(5)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('校园地图')),
      body: MapScaffold(
        myLocation: _myLocation,
        markers: _buildSpiritMarkers(),
        info: _infoPanel(context),
        mapBuilder: widget.mapBuilder,
        onPickLocation: (lat, lng) {
          final point = LatLng(lat, lng);
          setState(() => _myLocation = point);
          _loadNearby(around: point);
        },
      ),
    );
  }
}
