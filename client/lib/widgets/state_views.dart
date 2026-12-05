import 'package:flutter/material.dart';

import 'empty_view.dart';
import 'error_view.dart';
import 'loading_view.dart';

/// 统一三态组件：加载 / 空 / 失败。
///
/// 一个页面只需要判断当前属于哪种状态，三行接上；不要再各页面自己写
/// `CircularProgressIndicator` 或「加载中…」文案。
///
/// 最简三行：
/// ```dart
/// if (loading) return const StateView.loading();
/// if (error != null) return StateView.error(message: error, onAction: reload);
/// if (empty) return StateView.empty(message: '暂无数据');
/// ```
///
/// 带空态动作的完整写法：
/// ```dart
/// if (state.isLoading) return const StateView.loading();
/// if (state.isEmpty) {
///   return StateView.empty(
///     message: '还没有收藏，先去地图遇见一只精灵',
///     actionLabel: '去地图',
///     onAction: goToMap,
///   );
/// }
/// if (state.hasError) {
///   return StateView.error(message: state.error!, onAction: reload);
/// }
/// return ListView(...);
/// ```
///
/// 图鉴、背包、收藏三个页面已按这套接入；旧的 [LoadingView]、[ErrorView]、
/// [EmptyView] 保留不变，本组件只是给它们一个统一入口。
class StateView extends StatelessWidget {
  const StateView.loading({super.key, this.message = '正在加载…'})
    : _kind = _StateKind.loading,
      title = null,
      icon = null,
      actionLabel = null,
      onAction = null;

  const StateView.empty({
    super.key,
    required this.message,
    this.title,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  }) : _kind = _StateKind.empty;

  const StateView.error({
    super.key,
    required this.message,
    this.actionLabel = '重试',
    this.onAction,
  }) : _kind = _StateKind.error,
       title = null,
       icon = null;

  final _StateKind _kind;
  final String message;

  /// 空态标题；不传时直接把 [message] 当标题显示。
  final String? title;

  /// 空态图标；仅空态使用。
  final IconData? icon;

  /// 空 / 失败态的动作按钮文字；失败态默认「重试」。
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return switch (_kind) {
      _StateKind.loading => LoadingView(message: message),
      _StateKind.empty => EmptyView(
        title: title ?? message,
        message: title == null ? null : message,
        icon: icon ?? Icons.inbox_outlined,
        actionLabel: actionLabel,
        onAction: onAction,
      ),
      _StateKind.error => ErrorView(
        message: message,
        retryLabel: actionLabel ?? '重试',
        onRetry: onAction,
      ),
    };
  }
}

enum _StateKind { loading, empty, error }
