import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'core/theme.dart';
import 'features/auth/app_gate.dart';
import 'features/map/map_demo_page.dart';
import 'widgets/phone_frame.dart';

/// App 入口。
///
/// `main()` 只做一件事：把根组件挂到屏幕上。
/// 具体长什么样由 [PkmonApp] 决定；入口先经过 [AppGate] 的登录门禁。
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 提前打开无障碍语义树。地图上那个精灵挂了 Semantics 标签
  // （读屏会念「遇见攻城狮」），不开这个开关标签不会生效。
  SemanticsBinding.instance.ensureSemantics();
  runApp(const PkmonApp());
}

class PkmonApp extends StatelessWidget {
  const PkmonApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PKMon',
      // 关掉右上角那个 DEBUG 角标
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const AppGate(),
      // 开发用入口：直接打开真实地图页（第一周验收用，不影响正常流程）
      routes: <String, WidgetBuilder>{
        '/map-demo': (BuildContext context) => const MapDemoPage(),
      },

      // 保留 builder 作为全 App 唯一的布局接入点；PhoneFrame 已不再限制
      // 宽度，网页版任何窗口都铺满。三档信息摆放见
      // core/layout/responsive_layout.dart。
      builder: (context, child) =>
          PhoneFrame(child: child ?? const SizedBox.shrink()),
    );
  }
}
