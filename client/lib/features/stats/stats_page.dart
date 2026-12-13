import 'package:flutter/material.dart';

import '../../core/tokens.dart';
import '../../data/api/api_client.dart';
import '../../data/api/collection_api.dart';
import '../../data/model/collection_models.dart';
import '../../widgets/state_views.dart';
import 'stats_models.dart';

/// 统计页：按周 / 按区域 / 按物种三个维度看收录情况。
///
/// 数据来源：
///   * `GET /collection/stats?by=week|region|species`：三个维度的明细；
///   * `GET /collection/summary`：顶部总览（累计捕获、已收集种类）。
///
/// 三个维度的合计必须与概览的累计一致，否则说明口径有问题（服务端有测试卡这条）。
class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.client});

  final ApiClient client;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  static const List<String> _dims = <String>['week', 'region', 'species'];
  static const List<String> _titles = <String>['按周', '按区域', '按物种'];

  final Map<String, CollectionStats> _stats = <String, CollectionStats>{};
  CollectionSummary? _summary;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final summary = await HttpCollectionApi(widget.client).summary();
      final loaded = <String, CollectionStats>{};
      for (final dim in _dims) {
        final data = await widget.client.get('/collection/stats', query: <String, String>{'by': dim});
        loaded[dim] = parseStats(data, by: dim);
      }
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _stats
          ..clear()
          ..addAll(loaded);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '统计数据加载失败：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _dims.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('收录统计'),
          actions: <Widget>[
            IconButton(
              tooltip: '刷新',
              icon: const Icon(Icons.refresh),
              onPressed: _loading ? null : _load,
            ),
          ],
          bottom: const TabBar(
            tabs: <Widget>[
              Tab(text: '按周'),
              Tab(text: '按区域'),
              Tab(text: '按物种'),
            ],
          ),
        ),
        body: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const StateView.loading(message: '正在加载统计数据…');
    }
    if (_error != null) {
      return StateView.error(message: _error!, onAction: _load);
    }
    final summary = _summary;
    if (summary == null || summary.captureCount == 0) {
      return StateView.empty(
        title: '还没有收录记录',
        message: '去校园里遇见一只精灵并答对问题，这里就会有统计。',
        actionLabel: '刷新',
        onAction: _load,
      );
    }
    return TabBarView(
      children: _dims
          .map((dim) => _StatsTab(
                stats: _stats[dim],
                title: _titles[_dims.indexOf(dim)],
                summary: summary,
              ))
          .toList(),
    );
  }
}

class _StatsTab extends StatelessWidget {
  const _StatsTab({required this.stats, required this.title, required this.summary});

  final CollectionStats? stats;
  final String title;
  final CollectionSummary summary;

  @override
  Widget build(BuildContext context) {
    final data = stats;
    if (data == null || data.items.isEmpty) {
      return StateView.empty(message: '$title 暂无数据', actionLabel: null);
    }
    final maxCount = data.maxCount;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        _SummaryCard(summary: summary, dimensionTotal: data.total, title: title),
        const SizedBox(height: 12),
        ...data.items.map((item) => _StatRow(item: item, maxCount: maxCount)),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary, required this.dimensionTotal, required this.title});

  final CollectionSummary summary;
  final int dimensionTotal;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('累计捕获 ${summary.captureCount} 次 · 已收集 ${summary.collectedSpeciesCount}/${summary.totalSpeciesCount} 种',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 6),
            Text('$title合计 $dimensionTotal 次，与概览一致才说明口径正确。',
                style: const TextStyle(fontSize: 12, color: AppColors.secondaryText)),
          ],
        ),
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.item, required this.maxCount});

  final StatItem item;
  final int maxCount;

  @override
  Widget build(BuildContext context) {
    final ratio = maxCount <= 0 ? 0.0 : (item.count / maxCount).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(item.label, style: const TextStyle(fontSize: 13))),
              Text('${item.count} 次', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Container(
              height: 8,
              color: AppColors.divider,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: ratio,
                child: Container(color: AppColors.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
