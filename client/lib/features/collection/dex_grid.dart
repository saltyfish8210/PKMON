import 'package:flutter/material.dart';

import '../../core/layout/responsive_layout.dart';
import '../../core/tokens.dart';
import '../../data/model/collection_models.dart';
import '../../models/sprite.dart';

/// 只展示服务端目录，格子顺序、解锁与否都由同一份图鉴快照决定。
class DexGrid extends StatelessWidget {
  const DexGrid({super.key, required this.entries});

  final List<DexEntry> entries;

  @override
  Widget build(BuildContext context) {
    final tier = LayoutBreakpoints.of(MediaQuery.sizeOf(context).width);
    final columns = tier == WindowClass.expanded ? 8 : 4;
    const gap = AppSpacing.base * 2;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return GridView.count(
          crossAxisCount: columns,
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
          // 立绘区随格宽缩放，另给编号、名称各留一行，兼容系统大字体。
          mainAxisExtent:
              width +
              MediaQuery.textScalerOf(context).scale(AppFontSizes.body) * 4,
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [for (final entry in entries) _DexCell(entry: entry)],
        );
      },
    );
  }
}

class _DexCell extends StatelessWidget {
  const _DexCell({required this.entry});

  final DexEntry entry;

  // 兼容当前目录的完整资源路径与新立绘的短键。
  String get _assetPath {
    final key = entry.imageKey.trim();
    if (key.isEmpty) return AppAssets.spiritPlaceholder;
    return key.startsWith('assets/sprites/') ? key : 'assets/sprites/$key.png';
  }

  @override
  Widget build(BuildContext context) {
    final captured = entry.captured;
    final number = 'No.${entry.catalogNumber.toString().padLeft(3, '0')}';
    final name = captured ? entry.name : '未解锁';
    return Semantics(
      label: '$number $name${captured ? '，已收录 ${entry.count} 只' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.base * 2,
          horizontal: AppSpacing.base,
        ),
        decoration: BoxDecoration(
          color: captured ? AppColors.primarySoft : AppColors.divider,
          borderRadius: BorderRadius.circular(AppRadius.listCard),
          border: captured ? Border.all(color: AppColors.primary) : null,
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                number,
                style: TextStyle(
                  fontSize: AppFontSizes.secondary,
                  color: captured ? AppColors.primary : AppColors.secondaryText,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.base),
                child: captured
                    ? Image.asset(
                        _assetPath,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) =>
                            Image.asset(
                              AppAssets.spiritPlaceholder,
                              fit: BoxFit.contain,
                            ),
                      )
                    : const Center(
                        child: Icon(
                          Icons.question_mark_rounded,
                          size: AppSpacing.iconHitTarget,
                          color: AppColors.secondaryText,
                        ),
                      ),
              ),
            ),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppFontSizes.body,
                fontWeight: FontWeight.w600,
                color: captured ? AppColors.primary : AppColors.secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
