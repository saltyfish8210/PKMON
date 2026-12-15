import '../../data/api/api_client.dart';
import 'stats_models.dart';

/// 收录统计端口：按周 / 区域 / 物种取某一维度的统计。
///
/// 服务端契约见 `docs/api.md` 的 `GET /collection/stats`，三种口径的
/// 合计都严格等于 `/collection/summary` 的累计收录数。
abstract interface class StatsApi {
  Future<CollectionStats> fetch(String by);
}

/// 正式接口实现：`GET /collection/stats?by=week|region|species`。
class HttpStatsApi implements StatsApi {
  const HttpStatsApi(this._client);

  final ApiClient _client;

  @override
  Future<CollectionStats> fetch(String by) async {
    final data = await _client.get(
      '/collection/stats',
      query: <String, String>{'by': by},
    );
    return parseStats(data, by: by);
  }
}
