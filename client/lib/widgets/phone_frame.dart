import 'package:flutter/material.dart';

/// 网页版不再套「手机壳」：任何宽度都直接铺满。
///
/// 第一次迭代为了在桌面浏览器里模拟手机，曾把整个 App 收进 412（后来 620）
/// 像素宽的一列；投影时两边全是空白。第二次迭代按余星晨手册 3-1 去掉了这个
/// 固定宽度：
///
///   * >= 900：地图铺满，信息放右侧 320 侧栏；
///   * 600–900：地图铺满，信息放底部抽屉；
///   * < 600：全屏，无边框、无侧栏。
///
/// 这三档现在由 `LayoutBreakpoints` / `ResponsivePanelLayout`
/// （`core/layout/responsive_layout.dart`）统一判断，页面自己决定信息放哪。
/// 本类保留成 `MaterialApp.builder` 的接入点，避免全 App 多个入口。
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
