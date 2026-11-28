import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/widgets/phone_frame.dart';

void main() {
  testWidgets('网页版任何宽度都铺满，不再收成 412/620 手机壳', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1.0;

    const Key childKey = Key('frame-child');
    for (final Size size in <Size>[
      const Size(1920, 1080),
      const Size(800, 900),
      const Size(412, 915),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: PhoneFrame(
            child: Container(key: childKey, color: Colors.red),
          ),
        ),
      );

      expect(
        tester.getSize(find.byKey(childKey)),
        size,
        reason: '${size.width} 宽时孩子应铺满，而不是被限制成固定列宽',
      );
      expect(tester.takeException(), isNull);
    }
  });
}
