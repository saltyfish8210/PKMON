import 'device_location_provider.dart';
import 'location_provider.dart';
import 'simulated_location_provider.dart';

/// 位置来源工厂：真实 GPS 与课堂模拟一键切换，上层只依赖 [LocationProviderPort]。
///
/// - `useDevice: true` → [DeviceLocationProvider]（手机 GPS，WGS84 → GCJ02）；
/// - `useDevice: false` → [SimulatedLocationProvider]（地图点选 + 每 3 秒一条）。
LocationProviderPort create({required bool useDevice}) => useDevice
    ? DeviceLocationProvider()
    : SimulatedLocationProvider();
