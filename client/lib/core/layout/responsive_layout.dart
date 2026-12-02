import 'package:flutter/material.dart';

import '../tokens.dart';

/// 窗口宽度档位。
///
/// 全组统一用这一套断点，页面里不要再自己写 600 / 900：
///   * [compact]  < 600     手机全屏；
///   * [medium]   600–900   地图铺满 + 底部抽屉；
///   * [expanded] >= 900    地图铺满 + 右侧 320 信息栏。
enum WindowClass { compact, medium, expanded }

/// 断点判断。传 `constraints.maxWidth` 或 `MediaQuery.sizeOf(context).width`。
abstract final class LayoutBreakpoints {
  LayoutBreakpoints._();

  static WindowClass of(double width) {
    if (width >= AppSpacing.layoutExpandedBreakpoint) {
      return WindowClass.expanded;
    }
    if (width >= AppSpacing.layoutMediumBreakpoint) {
      return WindowClass.medium;
    }
    return WindowClass.compact;
  }
}

/// 主内容构建器。
///
/// [panelInset] 是底部信息面板在当前档位占用的高度：
///   * expanded 档为 0（信息在右侧栏，不压地图）；
///   * medium / compact 档为抽屉/浮层的高度。
///
/// 地图上的图例、缩放按钮用这个值把 `bottom` 往上抬，避免被面板遮住。
typedef ResponsiveContentBuilder = Widget Function(
  BuildContext context,
  double panelInset,
);

/// 侧栏 / 抽屉 / 浮层的固定 Key，测试与页面都可用它定位。
const Key responsivePanelSidebarKey = Key('responsive-panel-sidebar');
const Key responsivePanelDrawerKey = Key('responsive-panel-drawer');
const Key responsivePanelFloatingKey = Key('responsive-panel-floating');

/// 可复用的「主内容 + 信息面板」三档布局。
///
/// * expanded：`Row[Expanded(content), 320 侧栏]`，两边都不留白；
/// * medium：内容铺满，信息放底部抽屉（带把手、可滚动）；
/// * compact：内容全屏，信息放底部浮层卡片（inset 16）。
class ResponsivePanelLayout extends StatelessWidget {
  const ResponsivePanelLayout({
    super.key,
    this.content,
    this.contentBuilder,
    required this.panel,
    this.sidebarWidth = AppSpacing.infoSidebarWidth,
    this.mediumPanelHeightFactor = 0.36,
    this.compactPanelHeightFactor = 0.32,
  }) : assert(
          content != null || contentBuilder != null,
          'content 与 contentBuilder 至少提供一个',
        );

  /// 主内容（地图等）。与 [contentBuilder] 二选一。
  final Widget? content;

  /// 需要知道底部面板高度时用这个；与 [content] 二选一。
  final ResponsiveContentBuilder? contentBuilder;

  /// 信息面板内容。
  final Widget panel;

  /// expanded 档右侧栏宽度。
  final double sidebarWidth;

  /// medium 档抽屉高度占可用高度的比例。
  final double mediumPanelHeightFactor;

  /// compact 档浮层高度占可用高度的比例。
  final double compactPanelHeightFactor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final WindowClass tier = LayoutBreakpoints.of(constraints.maxWidth);
        final double height =
            constraints.maxHeight.isFinite ? constraints.maxHeight : 600.0;

        final double panelHeight = switch (tier) {
          WindowClass.expanded => 0.0,
          WindowClass.medium =>
            (height * mediumPanelHeightFactor).clamp(180.0, 320.0).toDouble(),
          WindowClass.compact =>
            (height * compactPanelHeightFactor).clamp(160.0, 260.0).toDouble(),
        };

        final Widget main =
            contentBuilder?.call(context, panelHeight) ?? content!;

        switch (tier) {
          case WindowClass.expanded:
            return Row(
              // 让右侧栏撑满整高，信息从顶部开始排；否则 Row 默认居中，
              // 侧栏只剩内容高度，看起来像悬在屏幕中间。
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(child: main),
                SizedBox(
                  width: sidebarWidth,
                  child: _SidePanel(
                    key: responsivePanelSidebarKey,
                    child: panel,
                  ),
                ),
              ],
            );
          case WindowClass.medium:
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                main,
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: panelHeight,
                  child: _BottomPanel(
                    key: responsivePanelDrawerKey,
                    showHandle: true,
                    floating: false,
                    child: panel,
                  ),
                ),
              ],
            );
          case WindowClass.compact:
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                main,
                Positioned(
                  left: AppSpacing.mapControlMargin,
                  right: AppSpacing.mapControlMargin,
                  bottom: AppSpacing.mapControlMargin,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: panelHeight),
                    child: _BottomPanel(
                      key: responsivePanelFloatingKey,
                      showHandle: false,
                      floating: true,
                      child: panel,
                    ),
                  ),
                ),
              ],
            );
        }
      },
    );
  }
}

/// 右侧信息栏：左侧一条分割线，全高、内部可滚动。
class _SidePanel extends StatelessWidget {
  const _SidePanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(left: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        // 只给有界高度，不强制包 ScrollView：
        // 下家可以传 Column（短信息），也可以传 ListView（附近精灵列表）。
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.cardPadding),
          child: child,
        ),
      ),
    );
  }
}

/// 底部抽屉 / 浮层卡片。
class _BottomPanel extends StatelessWidget {
  const _BottomPanel({
    super.key,
    required this.child,
    required this.showHandle,
    required this.floating,
  });

  final Widget child;
  final bool showHandle;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = floating
        ? BorderRadius.circular(AppRadius.listCard)
        : const BorderRadius.vertical(top: Radius.circular(AppRadius.listCard));

    return Material(
      color: AppColors.surface,
      elevation: 6,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (showHandle)
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: AppSpacing.base * 2),
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            // Flexible 给有界高度：Column 会按内容收缩，
            // ListView 则可以在抽屉里正常滚动。
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.cardPadding,
                  AppSpacing.base * 3,
                  AppSpacing.cardPadding,
                  AppSpacing.base * 4,
                ),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
