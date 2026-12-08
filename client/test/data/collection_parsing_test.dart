import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/data/api/api_failure.dart';
import 'package:pkmon_app/data/model/collection_models.dart';

/// 收藏解析（手册 4-3「收藏解析：空列表、正常、字段缺失」）。
///
/// HTTP 层的正常解析在 `collection_api_test.dart` / `collection_detail_api_test.dart`；
/// 这里补的是模型层边界：空列表与字段缺失。
void main() {
  group('空列表', () {
    test('图鉴空列表：0 收录且条目为空', () {
      final dex = DexView.fromJson(<String, dynamic>{
        'collectedSpeciesCount': 0,
        'totalSpeciesCount': 8,
        'entries': <Object?>[],
      });
      expect(dex.entries, isEmpty);
      expect(dex.collectedSpeciesCount, 0);
      expect(dex.totalSpeciesCount, 8);
    });

    test('背包空列表：总数为 0 且条目为空', () {
      final bag = BagView.fromJson(<String, dynamic>{
        'totalCount': 0,
        'speciesCount': 0,
        'entries': <Object?>[],
      });
      expect(bag.entries, isEmpty);
      expect(bag.totalCount, 0);
      expect(bag.speciesCount, 0);
    });
  });

  group('字段缺失', () {
    test('概览缺 collectedSpeciesCount 视为契约违约', () {
      expect(
        () => CollectionSummary.fromJson(<String, dynamic>{
          'totalSpeciesCount': 8,
          'captureCount': 0,
        }),
        throwsA(isA<ApiFailure>()
            .having((e) => e.kind, 'kind', FailureKind.protocol)),
      );
    });

    test('图鉴条目缺 speciesId 视为契约违约', () {
      expect(
        () => DexView.fromJson(<String, dynamic>{
          'collectedSpeciesCount': 0,
          'totalSpeciesCount': 8,
          'entries': <Object?>[
            <String, dynamic>{'name': '攻城狮', 'count': 0},
          ],
        }),
        throwsA(isA<ApiFailure>()
            .having((e) => e.kind, 'kind', FailureKind.protocol)),
      );
    });

    test('背包缺 totalCount 视为契约违约', () {
      expect(
        () => BagView.fromJson(<String, dynamic>{
          'speciesCount': 0,
          'entries': <Object?>[],
        }),
        throwsA(isA<ApiFailure>()
            .having((e) => e.kind, 'kind', FailureKind.protocol)),
      );
    });
  });
}
