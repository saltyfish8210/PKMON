import 'package:flutter/material.dart';

import '../../core/tokens.dart';
import 'nearby_spirits.dart';

/// 点精灵标记后弹出的卡片：编号、名字、地点、距离和「遇见」。
///
/// 卡片只做展示和转发回调，不自己发网络请求；「遇见」由地图页接手，
/// 进答题页前的地图状态（中心、缩放、我在这里）都留在原页面里。
class SpiritCard extends StatelessWidget {
  const SpiritCard({
    super.key,
    required this.spirit,
    required this.onEncounter,
    this.catalogNumber,
    this.onClose,
  });

  final NearbySpirit spirit;
  final VoidCallback onEncounter;

  /// 图鉴编号；共享状态还没拿到时为空，卡片退回显示物种 ID。
  final int? catalogNumber;

  /// 关闭卡片；为空时不显示关闭按钮。
  final VoidCallback? onClose;

  String get numberLabel => catalogNumber == null
      ? spirit.speciesId
      : 'No.${catalogNumber!.toString().padLeft(3, '0')}';

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const Key('spirit-card'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Image.asset(
                  spirit.assetPath,
                  width: 56,
                  height: 56,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => const SizedBox(
                    width: 56,
                    height: 56,
                    child: Icon(
                      Icons.catching_pokemon,
                      size: 40,
                      color: AppColors.accent,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        numberLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.secondaryText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        spirit.name,
                        style: const TextStyle(
                          fontSize: AppFontSizes.body,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        spirit.regionName,
                        style: const TextStyle(
                          fontSize: AppFontSizes.secondary,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onClose != null)
                  IconButton(
                    key: const Key('spirit-card-close'),
                    tooltip: '关闭',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: onClose,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                const Icon(
                  Icons.near_me_outlined,
                  size: 16,
                  color: AppColors.secondaryText,
                ),
                const SizedBox(width: 4),
                Text(
                  '距你 ${spirit.distanceMeters} 米',
                  style: const TextStyle(
                    fontSize: AppFontSizes.secondary,
                    color: AppColors.secondaryText,
                  ),
                ),
                const Spacer(),
                FilledButton(
                  key: const Key('spirit-card-encounter'),
                  // 与地图控件一致，点击热区不低于 44。
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(64, 44),
                  ),
                  onPressed: onEncounter,
                  child: const Text('遇见'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
