import 'dart:convert';

import 'package:latlong2/latlong.dart';

/// 附近精灵（对应 GET /api/v1/capture/nearby 的 items 元素）。
///
/// 服务端返回的是"精灵所在的区域中心"坐标（latitude/longitude），
/// 不是精灵的精确点；画在地图上时就直接用这个坐标。
class NearbySpirit {
  const NearbySpirit({
    required this.spawnId,
    required this.speciesId,
    required this.name,
    required this.iconKey,
    required this.distanceMeters,
    required this.regionName,
    required this.position,
  });

  final String spawnId;
  final String speciesId;
  final String name;

  /// 立绘键，服务端已去掉 assets/sprites/ 前缀与 .png 后缀。
  final String iconKey;
  final int distanceMeters;
  final String regionName;
  final LatLng position;

  /// 立绘资源路径。
  String get assetPath => 'assets/sprites/$iconKey.png';

  factory NearbySpirit.fromJson(Map<String, dynamic> json) {
    return NearbySpirit(
      spawnId: json['spawnId'] as String,
      speciesId: json['speciesId'] as String,
      name: json['name'] as String,
      iconKey: json['iconKey'] as String,
      distanceMeters: (json['distanceMeters'] as num).toInt(),
      regionName: (json['regionName'] as String?) ?? '',
      position: LatLng(
        (json['latitude'] as num).toDouble(),
        (json['longitude'] as num).toDouble(),
      ),
    );
  }
}

/// 从 `/api/v1/capture/nearby` 的响应体里取出附近精灵列表。
///
/// 入参 `body` 是接口返回的原始 JSON 字符串（`{"code":0,"data":{"items":[...]}}`）。
/// 之所以不在这里发请求，是为了让地图层不依赖具体的 HTTP 客户端：
/// 页面拿到响应后调用本函数即可，方便单测。
List<NearbySpirit> parseNearbySpirits(String body) {
  final decoded = json.decode(body) as Map<String, dynamic>;
  final data = decoded['data'] as Map<String, dynamic>?;
  final items = (data?['items'] as List<dynamic>?) ?? const <dynamic>[];
  return items
      .map((e) => NearbySpirit.fromJson(e as Map<String, dynamic>))
      .toList(growable: false);
}

/// 组装查询参数（半径默认 200 米，与服务端上限 20000 米兼容）。
String nearbyQuery(double lat, double lng, {int radius = 200}) {
  final latText = lat.toStringAsFixed(6);
  final lngText = lng.toStringAsFixed(6);
  return 'lat=$latText&lng=$lngText&radius=$radius';
}
