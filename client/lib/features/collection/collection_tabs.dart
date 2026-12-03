import 'package:flutter/material.dart';

import '../../data/model/collection_models.dart';
import '../../widgets/empty_view.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import 'collection_state.dart';

/// 图鉴页签：只监听 [CollectionState]，自己不发请求（12-03）。
///
/// 页面第一次打开时如果还没有数据，显示统一的加载态；
/// 加载失败显示三态组件里的错误态，重试仍然走同一个 [CollectionState.refresh]。
class DexTab extends StatelessWidget {
  const DexTab({super.key, required this.state});

  final CollectionState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final summary = state.summary;
        if (summary == null) return _placeholder(context);
        final entries = state.dex?.entries ?? const <DexEntry>[];
        return ListView(
          children: [
            ListTile(
              title: Text(
                '图鉴 ${summary.collectedSpeciesCount} / ${summary.totalSpeciesCount}',
              ),
            ),
            if (entries.isEmpty)
              const EmptyView(
                title: '图鉴还没有内容',
                message: '服务端目录为空，稍后重试。',
                icon: Icons.menu_book_outlined,
              )
            else
              for (final entry in entries)
                ListTile(
                  leading: Image.asset(
                    entry.imageKey,
                    width: 44,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox(width: 44, height: 44),
                  ),
                  title: Text('${entry.catalogNumber}. ${entry.name}'),
                  subtitle: Text(entry.description),
                  trailing: Text(entry.captured ? '×${entry.count}' : '未收录'),
                ),
          ],
        );
      },
    );
  }

  Widget _placeholder(BuildContext context) {
    if (state.loading) {
      return const LoadingView(message: '正在读取图鉴…');
    }
    final error = state.error;
    if (error != null) {
      return ErrorView(message: error, onRetry: state.refresh);
    }
    return const SizedBox.shrink();
  }
}

/// 背包页签：同样只监听 [CollectionState]。
class BagTab extends StatelessWidget {
  const BagTab({super.key, required this.state, this.onGoToMap});

  final CollectionState state;

  /// 空态里的「回到地图」；由外壳切换页签，背包页自己不做导航。
  final VoidCallback? onGoToMap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final bag = state.bag;
        if (bag == null) return _placeholder();
        return ListView(
          children: [
            ListTile(title: Text('我的精灵 · ${bag.totalCount} 只')),
            if (bag.entries.isEmpty)
              EmptyView(
                title: '背包里还没有精灵',
                message: '回到地图，完成第一次相遇。',
                icon: Icons.backpack_outlined,
                actionLabel: onGoToMap == null ? null : '回到地图',
                onAction: onGoToMap,
              )
            else
              for (final entry in bag.entries)
                ListTile(
                  title: Text(entry.name),
                  trailing: Text('×${entry.count}'),
                ),
          ],
        );
      },
    );
  }

  Widget _placeholder() {
    if (state.loading) {
      return const LoadingView(message: '正在读取背包…');
    }
    final error = state.error;
    if (error != null) {
      return ErrorView(message: error, onRetry: state.refresh);
    }
    return const SizedBox.shrink();
  }
}
