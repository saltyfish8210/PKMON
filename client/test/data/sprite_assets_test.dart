import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/data/model/collection_models.dart';
import 'package:pkmon_app/models/sprite.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DexEntry entry(String? key) => DexEntry.fromJson({
    'speciesId': key ?? 'study_spirit',
    'name': '图鉴测试',
    'count': 1,
    'imageKey': key,
  });

  test('图鉴兼容旧版完整路径，缺失或空键使用占位图', () {
    expect(entry(AppAssets.siegeLion).imageKey, AppAssets.siegeLion);
    expect(entry(null).imageKey, AppAssets.spiritPlaceholder);
    expect(entry('  ').imageKey, AppAssets.spiritPlaceholder);
  });

  test('八个短键均能加载不同的 256 × 256 透明立绘', () async {
    const keys = [
      'siege_lion',
      'study_spirit',
      'ink_owl',
      'fern_fox',
      'orbit_cat',
      'wave_otter',
      'prism_deer',
      'bridge_beaver',
    ];
    final sprites = <Uint8List>[];
    for (final key in keys) {
      final path = entry(key).imageKey;
      expect(path, 'assets/sprites/$key.png');
      final bytes = await rootBundle.load(path);
      final codec = await ui.instantiateImageCodec(
        Uint8List.sublistView(bytes),
      );
      final image = (await codec.getNextFrame()).image;
      try {
        expect(image.width, 256, reason: key);
        expect(image.height, 256, reason: key);
        final pixels = (await image.toByteData())!;
        expect(pixels.getUint8(3), 0, reason: key);
        expect(pixels.getUint8((128 * 256 + 128) * 4 + 3), 255, reason: key);
        final rgba = Uint8List.sublistView(pixels);
        expect(
          sprites.any((other) => listEquals(other, rgba)),
          isFalse,
          reason: '立绘像素重复：$key',
        );
        sprites.add(rgba);
      } finally {
        image.dispose();
        codec.dispose();
      }
    }
  });
}
