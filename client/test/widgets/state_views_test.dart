import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/widgets/empty_view.dart';
import 'package:pkmon_app/widgets/error_view.dart';
import 'package:pkmon_app/widgets/loading_view.dart';
import 'package:pkmon_app/widgets/state_views.dart';

Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('加载态显示进度与说明', (tester) async {
    await tester.pumpWidget(wrap(const LoadingView(message: '正在恢复登录状态…')));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('正在恢复登录状态…'), findsOneWidget);
  });

  testWidgets('错误态显示说明并可重试', (tester) async {
    var retried = 0;
    await tester.pumpWidget(wrap(ErrorView(
      message: '网络异常',
      onRetry: () => retried++,
    )));

    expect(find.text('网络异常'), findsOneWidget);
    await tester.tap(find.text('重试'));
    expect(retried, 1);
  });

  testWidgets('错误态没有回调时不显示无效按钮', (tester) async {
    await tester.pumpWidget(wrap(const ErrorView(message: '网络异常')));

    expect(find.text('网络异常'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
  });

  testWidgets('空态显示标题、说明和动作', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(wrap(EmptyView(
      title: '还没有记录',
      message: '完成一次相遇后再来看看。',
      actionLabel: '回到地图',
      onAction: () => tapped++,
    )));

    expect(find.text('还没有记录'), findsOneWidget);
    expect(find.text('完成一次相遇后再来看看。'), findsOneWidget);
    await tester.tap(find.text('回到地图'));
    expect(tapped, 1);
  });

  testWidgets('StateView.loading 显示说明', (tester) async {
    await tester.pumpWidget(
      wrap(const StateView.loading(message: '正在加载精灵…')),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('正在加载精灵…'), findsOneWidget);
  });

  testWidgets('StateView.empty 把 message 当标题并带动作', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      wrap(StateView.empty(
        message: '还没有精灵，先去图书馆驻留 6 秒',
        actionLabel: '去图书馆',
        onAction: () => tapped++,
      )),
    );

    expect(find.text('还没有精灵，先去图书馆驻留 6 秒'), findsOneWidget);
    await tester.tap(find.text('去图书馆'));
    expect(tapped, 1);
  });

  testWidgets('StateView.empty 也可同时给标题和说明', (tester) async {
    await tester.pumpWidget(
      wrap(const StateView.empty(
        title: '图鉴还没有内容',
        message: '服务端目录为空，稍后重试。',
      )),
    );

    expect(find.text('图鉴还没有内容'), findsOneWidget);
    expect(find.text('服务端目录为空，稍后重试。'), findsOneWidget);
  });

  testWidgets('StateView.error 默认可重试', (tester) async {
    var retried = 0;
    await tester.pumpWidget(
      wrap(StateView.error(
        message: '网络开小差了',
        onAction: () => retried++,
      )),
    );

    expect(find.text('网络开小差了'), findsOneWidget);
    await tester.tap(find.text('重试'));
    expect(retried, 1);
  });
}
