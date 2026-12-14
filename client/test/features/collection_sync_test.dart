import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pkmon_app/features/home_shell.dart';

import '../data/test_support.dart';

const String _spawnId = '00000000-0000-4000-8000-000000000002';
const String _challengeId = '00000000-0000-4000-8000-000000000003';

Map<String, dynamic> _summaryJson(bool captured) => <String, dynamic>{
  'collectedSpeciesCount': captured ? 1 : 0,
  'totalSpeciesCount': 8,
  'captureCount': captured ? 1 : 0,
};

Map<String, dynamic> _dexJson(bool captured) => <String, dynamic>{
  'collectedSpeciesCount': captured ? 1 : 0,
  'totalSpeciesCount': 8,
  'entries': <Map<String, dynamic>>[
    <String, dynamic>{
      'speciesId': 'siege_lion',
      'name': '攻城狮',
      'catalogNumber': 1,
      'description': '背着键盘穿过机房。',
      'imageKey': 'assets/sprites/siege_lion.png',
      'count': captured ? 1 : 0,
      'firstCapturedAt': captured ? '2026-12-03T10:00:00Z' : null,
    },
  ],
};

Map<String, dynamic> _bagJson(bool captured) => <String, dynamic>{
  'totalCount': captured ? 1 : 0,
  'speciesCount': captured ? 1 : 0,
  'entries': captured
      ? <Map<String, dynamic>>[
          <String, dynamic>{
            'speciesId': 'siege_lion',
            'name': '攻城狮',
            'count': 1,
          },
        ]
      : <Map<String, dynamic>>[],
};

Map<String, dynamic> _nearbyJson(bool captured) => <String, dynamic>{
  'items': captured
      ? <Map<String, dynamic>>[]
      : <Map<String, dynamic>>[
          <String, dynamic>{
            'spawnId': _spawnId,
            'speciesId': 'siege_lion',
            'name': '攻城狮',
            'iconKey': 'siege_lion',
            'distanceMeters': 12,
            'regionName': '图书馆',
            'latitude': 39.991863,
            'longitude': 116.309880,
          },
        ],
};

Map<String, dynamic> _challengeJson() => <String, dynamic>{
  'challengeId': _challengeId,
  'spawnId': _spawnId,
  'speciesId': 'siege_lion',
  'speciesName': '攻城狮',
  'questionId': 'hello_world_001',
  'questionText': '执行 print("hello world") 后输出什么',
  'options': <Map<String, dynamic>>[
    <String, dynamic>{'optionId': 'A', 'text': 'hello world'},
    <String, dynamic>{'optionId': 'B', 'text': '"hello world"'},
  ],
  'expiresAt': '2026-12-03T10:05:00Z',
};

Map<String, dynamic> _answerJson() => <String, dynamic>{
  'challengeId': _challengeId,
  'requestId': '00000000-0000-4000-8000-000000000006',
  'result': 'CORRECT',
  'captureRecordId': '00000000-0000-4000-8000-000000000004',
  'speciesId': 'siege_lion',
};

Map<String, dynamic> _statsJson(bool captured, String by) {
  final count = captured ? 1 : 0;
  final items = switch (by) {
    'week' => <Map<String, dynamic>>[
      <String, dynamic>{'key': '2026-W50', 'label': '第 50 周', 'count': count},
    ],
    'region' => <Map<String, dynamic>>[
      <String, dynamic>{'key': 'library', 'label': '图书馆', 'count': count},
    ],
    'species' => <Map<String, dynamic>>[
      <String, dynamic>{'key': 'siege_lion', 'label': '攻城狮', 'count': count},
    ],
    _ => <Map<String, dynamic>>[],
  };
  return <String, dynamic>{'by': by, 'total': count, 'items': items};
}

/// 一个会随捕获改变返回值的假后端：答对之前 0/8，答对之后 1/8。
///
/// 四个页面的数字都来自它，因此只要有一处没跟着共享状态刷新，
/// 下面的断言就会失败。
class _Server {
  _Server({this.wrongAnswer = false});

  final bool wrongAnswer;
  bool captured = false;
  final List<String> requests = <String>[];

  MockClient get client => MockClient((request) async {
    final path = request.url.pathSegments.last;
    requests.add('${request.method} $path');
    return switch (path) {
      'summary' => envelope(_summaryJson(captured)),
      'dex' => envelope(_dexJson(captured)),
      'bag' => envelope(_bagJson(captured)),
      'stats' => envelope(
        _statsJson(captured, request.url.queryParameters['by'] ?? 'week'),
      ),
      'nearby' => envelope(_nearbyJson(captured)),
      'challenge' => envelope(_challengeJson()),
      'answer' => _answer(),
      _ => jsonResponse(<String, dynamic>{
        'code': 40401,
        'message': 'not found',
        'data': null,
      }, status: 404),
    };
  });

  http.Response _answer() {
    if (wrongAnswer) {
      captured = false;
      return envelope(<String, dynamic>{
        'challengeId': _challengeId,
        'requestId': '00000000-0000-4000-8000-000000000006',
        'result': 'WRONG',
        'speciesId': 'siege_lion',
      });
    }
    captured = true;
    return envelope(_answerJson());
  }

  int count(String request) => requests.where((r) => r == request).length;
}

void main() {
  testWidgets('答对返回后，地图/图鉴/背包/统计四处同时更新，无需手动刷新', (tester) async {
    final server = _Server();
    final client = clientWith(server.client);
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeShell(accountClient: client, nickname: '验收'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('收集 0 / 8'), findsOneWidget);
    expect(server.count('GET summary'), 1);

    // 地图上点「遇见攻城狮」→ 答题 → 答对
    await tester.tap(find.text('遇见攻城狮'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A  hello world'));
    await tester.pumpAndSettle();
    expect(find.text('成为伙伴了！'), findsOneWidget);

    // 成功页直接返回地图，不点任何刷新按钮
    await tester.tap(find.text('返回地图'));
    await tester.pumpAndSettle();

    // 1. 地图收集数
    expect(find.text('收集 1 / 8'), findsOneWidget);

    // 2. 图鉴
    await tester.tap(find.text('图鉴').last);
    await tester.pumpAndSettle();
    expect(find.text('图鉴 1 / 8'), findsOneWidget);

    // 3. 背包
    await tester.tap(find.text('我的精灵').last);
    await tester.pumpAndSettle();
    expect(find.text('我的精灵 · 1 只'), findsOneWidget);

    // 4. 统计（我的页的「已收集种类」）
    await tester.tap(find.text('我的').last);
    await tester.pumpAndSettle();
    expect(find.text('1 / 8'), findsOneWidget);

    // 5. 统计页：从共享状态取数，捕获后打开就是最新数字，不额外发请求、不点刷新
    await tester.ensureVisible(find.text('收录统计（按周 / 区域 / 物种）'));
    await tester.tap(find.text('收录统计（按周 / 区域 / 物种）'));
    await tester.pumpAndSettle();
    expect(find.text('累计捕获 1 次 · 已收集 1/8 种'), findsOneWidget);
    expect(find.text('第 50 周'), findsOneWidget);
    expect(find.text('1 次'), findsOneWidget);
    await tester.tap(find.text('按区域'));
    await tester.pumpAndSettle();
    expect(find.text('图书馆'), findsOneWidget);
    await tester.tap(find.text('按物种'));
    await tester.pumpAndSettle();
    expect(find.text('攻城狮'), findsOneWidget);

    // 捕获成功后只刷新一次收藏：启动一次 + 捕获一次，之后切页签不再请求。
    expect(server.count('GET summary'), 2);
    expect(server.count('GET dex'), 2);
    expect(server.count('GET bag'), 2);
    expect(server.count('GET stats'), 6);
    expect(
      server.requests.where((r) => r.startsWith('POST')).toList(),
      <String>['POST challenge', 'POST answer'],
    );
  });

  testWidgets('没答对就返回时，四处数字都不变，也不多发收藏请求', (tester) async {
    final server = _Server(wrongAnswer: true);
    final client = clientWith(server.client);
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeShell(accountClient: client, nickname: '验收'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('收集 0 / 8'), findsOneWidget);

    await tester.tap(find.text('遇见攻城狮'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A  hello world'));
    await tester.pumpAndSettle();
    expect(find.text('这次没有答对，可以再试一次。'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('收集 0 / 8'), findsOneWidget);
    expect(server.count('GET summary'), 1);
    expect(server.count('GET dex'), 1);
    expect(server.count('GET bag'), 1);
    expect(server.count('GET stats'), 3);
  });
}
