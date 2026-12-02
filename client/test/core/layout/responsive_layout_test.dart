import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/core/layout/responsive_layout.dart';

Widget _harness() {
  return MaterialApp(
    home: Scaffold(
      body: ResponsivePanelLayout(
        content: const ColoredBox(
          key: Key('content'),
          color: Colors.green,
        ),
        panel: const Text('信息面板'),
      ),
    ),
  );
}

Future<void> _pumpAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  await tester.pumpWidget(_harness());
}

void main() {
  testWidgets('expanded：>=900 右侧 320 侧栏，主内容占剩余宽度', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pumpAt(tester, const Size(1200, 800));

    expect(find.byKey(responsivePanelSidebarKey), findsOneWidget);
    expect(find.byKey(responsivePanelDrawerKey), findsNothing);
    expect(find.byKey(responsivePanelFloatingKey), findsNothing);

    expect(
      tester.getSize(find.byKey(responsivePanelSidebarKey)).width,
      320,
    );
    expect(
      tester.getSize(find.byKey(const Key('content'))).width,
      880,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('medium：600–900 底部抽屉，无侧栏', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pumpAt(tester, const Size(800, 900));

    expect(find.byKey(responsivePanelDrawerKey), findsOneWidget);
    expect(find.byKey(responsivePanelSidebarKey), findsNothing);
    expect(find.byKey(responsivePanelFloatingKey), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compact：<600 底部浮层，无侧栏/抽屉', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pumpAt(tester, const Size(412, 915));

    expect(find.byKey(responsivePanelFloatingKey), findsOneWidget);
    expect(find.byKey(responsivePanelSidebarKey), findsNothing);
    expect(find.byKey(responsivePanelDrawerKey), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('断点边界：900 侧栏、899 抽屉、600 抽屉、599 浮层', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1.0;

    Future<void> check(double width) async {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(_harness());
      final bool isSidebar = find.byKey(responsivePanelSidebarKey).evaluate().isNotEmpty;
      final bool isDrawer = find.byKey(responsivePanelDrawerKey).evaluate().isNotEmpty;
      final bool isFloating = find.byKey(responsivePanelFloatingKey).evaluate().isNotEmpty;
      if (width >= 900) {
        expect(isSidebar, isTrue, reason: '${width}px 应是侧栏');
        expect(isDrawer || isFloating, isFalse, reason: '${width}px 不应有底部面板');
      } else if (width >= 600) {
        expect(isDrawer, isTrue, reason: '${width}px 应是底部抽屉');
        expect(isSidebar || isFloating, isFalse, reason: '${width}px 不应有侧栏/浮层');
      } else {
        expect(isFloating, isTrue, reason: '${width}px 应是底部浮层');
        expect(isSidebar || isDrawer, isFalse, reason: '${width}px 不应有侧栏/抽屉');
      }
      expect(tester.takeException(), isNull);
    }

    await check(900);
    await check(899);
    await check(600);
    await check(599);
  });
}
