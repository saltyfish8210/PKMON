import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/tokens.dart';
import 'nearby_spirits.dart';

/// 地图上的精灵标记：48×48 立绘 + 底部小尖角指向坐标点。
///
/// 点标记只负责「选中」，由地图页弹出卡片；不要在标记里直接进答题页。
class SpiritMarker extends StatelessWidget {
  const SpiritMarker({super.key, required this.spirit, required this.onTap});

  final NearbySpirit spirit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '精灵：${spirit.name}，点击查看',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Image.asset(
              spirit.assetPath,
              width: 48,
              height: 48,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  Icons.catching_pokemon,
                  size: 36,
                  color: AppColors.accent,
                ),
              ),
            ),
            CustomPaint(
              size: const Size(10, 6),
              painter: _SpiritTipPainter(color: AppColors.accent),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpiritTipPainter extends CustomPainter {
  const _SpiritTipPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ui.Path path = ui.Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SpiritTipPainter oldDelegate) =>
      oldDelegate.color != color;
}
