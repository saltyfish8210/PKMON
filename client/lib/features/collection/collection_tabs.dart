import 'package:flutter/material.dart';

import '../../core/tokens.dart';
import '../../data/model/collection_models.dart';
import '../../widgets/section_header.dart';
import '../../widgets/state_views.dart';
import 'collection_state.dart';
import 'dex_grid.dart';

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
        final collected = entries.where((entry) => entry.captured);
        final complete =
            summary.totalSpeciesCount > 0 &&
            summary.collectedSpeciesCount == summary.totalSpeciesCount;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSpacing.layoutMediumBreakpoint * 2,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.cardPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    eyebrow: 'CAMPUS FIELD NOTES',
                    title:
                        '图鉴 ${summary.collectedSpeciesCount} / ${summary.totalSpeciesCount}',
                    subtitle: complete ? '已点亮全部校园精灵。' : '在地图上遇见精灵，答对题目即可点亮图鉴。',
                  ),
                  const SizedBox(height: AppSpacing.cardPadding),
                  if (state.error case final error?)
                    StateView.error(message: error, onAction: state.refresh),
                  if (entries.isNotEmpty)
                    DexGrid(entries: entries)
                  else if (state.error == null)
                    const StateView.empty(
                      title: '图鉴还没有内容',
                      message: '服务端目录为空，稍后重试。',
                      icon: Icons.menu_book_outlined,
                    ),
                  if (collected.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.captureSide),
                    const Text(
                      '收录笔记',
                      style: TextStyle(
                        fontSize: AppFontSizes.question,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    for (final entry in collected)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Wrap(
                          spacing: AppSpacing.base * 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('${entry.catalogNumber}. ${entry.name}'),
                            Text(
                              '×${entry.count}',
                              style: const TextStyle(color: AppColors.primary),
                            ),
                          ],
                        ),
                        subtitle: Text(entry.description),
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _placeholder(BuildContext context) {
    if (state.loading) {
      return const StateView.loading(message: '正在读取图鉴…');
    }
    final error = state.error;
    if (error != null) {
      return StateView.error(message: error, onAction: state.refresh);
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
              StateView.empty(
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
      return const StateView.loading(message: '正在读取背包…');
    }
    final error = state.error;
    if (error != null) {
      return StateView.error(message: error, onAction: state.refresh);
    }
    return const SizedBox.shrink();
  }
}
