/// 统计接口的数据模型。
///
/// 服务端返回（`GET /api/v1/collection/stats?by=...` 的 data 部分）：
/// ```json
/// {"by":"region","total":1,
///  "items":[{"key":"library","label":"图书馆","count":1},
///           {"key":"lake","label":"未名湖","count":0}]}
/// ```
/// 三个维度（week / region / species）结构一致，只是 key 的含义不同。
library;

/// 一条统计记录：某周 / 某区域 / 某物种的收录次数。
class StatItem {
  const StatItem({required this.key, required this.label, required this.count});

  final String key;
  final String label;
  final int count;
}

/// 一个维度的完整统计。
class CollectionStats {
  const CollectionStats({
    required this.by,
    required this.total,
    required this.items,
  });

  /// 维度名：week / region / species。
  final String by;

  /// 该维度的合计次数（服务端已算好，与收藏概览的累计一致）。
  final int total;
  final List<StatItem> items;

  /// 条目里最大的次数，用于画水平条的比例。
  int get maxCount => items.fold<int>(0, (m, e) => e.count > m ? e.count : m);
}

/// 解析统计接口返回。
///
/// 入参是 `ApiClient.get` 返回的 data Map（已由客户端解开 envelope）。
CollectionStats parseStats(Map<String, dynamic> json, {required String by}) {
  final rawItems = json['items'];
  final items = <StatItem>[];
  if (rawItems is List) {
    for (final raw in rawItems) {
      if (raw is Map) {
        final map = raw.map((k, v) => MapEntry(k.toString(), v));
        final count = map['count'];
        items.add(
          StatItem(
            key: (map['key'] ?? '').toString(),
            label: (map['label'] ?? map['key'] ?? '').toString(),
            count: count is num ? count.toInt() : 0,
          ),
        );
      }
    }
  }
  final totalRaw = json['total'];
  final total = totalRaw is num
      ? totalRaw.toInt()
      : items.fold<int>(0, (sum, e) => sum + e.count);
  return CollectionStats(
    by: (json['by'] ?? by).toString(),
    total: total,
    items: items,
  );
}
