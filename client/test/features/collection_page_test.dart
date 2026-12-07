import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pkmon_app/data/api/api_failure.dart';
import 'package:pkmon_app/data/fakes/fakes.dart';
import 'package:pkmon_app/data/model/collection_models.dart';
import 'package:pkmon_app/features/collection/collection_page.dart';

/// 错误态统一（手册第三周 12-07）：断网 / 超时都要给提示并可重试。
void main() {
  CollectionSummary summary() => const CollectionSummary(
        collectedSpeciesCount: 1,
        totalSpeciesCount: 8,
        captureCount: 1,
      );

  testWidgets('断网时显示重试，点击重试后恢复概览', (tester) async {
    final api = FakeCollectionApi(
      failure: const ApiFailure(FailureKind.network, '连不上后端服务，请检查网络'),
    );
    await tester.pumpWidget(MaterialApp(home: CollectionPage(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('连不上后端服务，请检查网络'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);

    api.failure = null;
    api.summaryResponse = summary();
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(find.text('已收集 1 / 8 种'), findsOneWidget);
    expect(api.calls, 2);
  });

  testWidgets('超时时显示重试，提示文案来自统一错误映射', (tester) async {
    final api = FakeCollectionApi(
      failure: const ApiFailure(FailureKind.timeout, '请求超时，请稍后重试'),
    );
    await tester.pumpWidget(MaterialApp(home: CollectionPage(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('请求超时，请稍后重试'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });
}
