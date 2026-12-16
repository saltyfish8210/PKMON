import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pkmon_app/features/home_shell.dart';

import '../data/test_support.dart';

const String _siegeSpawnId = '00000000-0000-4000-8000-000000000002';
const String _studySpiritSpawnId = '00000000-0000-4000-8000-000000000007';
const String _challengeId = '00000000-0000-4000-8000-000000000003';

/// 假后端里的一个物种：目录编号、遭遇 id、题目与正确答案。
class _Species {
  const _Species({
    required this.id,
    required this.name,
    required this.number,
    required this.spawnId,
    required this.questionId,
    required this.questionText,
    required this.options,
    required this.correctOptionId,
  });

  final String id;
  final String name;
  final int number;
  final String spawnId;
  final String questionId;
  final String questionText;
  final List<Map<String, String>> options;
  final String correctOptionId;
}

const _Species _siegeLion = _Species(
  id: 'siege_lion',
  name: '攻城狮',
  number: 1,
  spawnId: _siegeSpawnId,
  questionId: 'hello_world_001',
  questionText: '执行 print("hello world") 后输出什么',
  options: <Map<String, String>>[
    <String, String>{'optionId': 'A', 'text': 'hello world'},
    <String, String>{'optionId': 'B', 'text': '"hello world"'},
  ],
  correctOptionId: 'A',
);

const _Species _studySpirit = _Species(
  id: 'study_spirit',
  name: '自习精灵',
  number: 2,
  spawnId: _studySpiritSpawnId,
  questionId: 'study_spirit_001',
  questionText: '连续学习 25 分钟后休息 5 分钟，这种时间管理方法通常叫什么？',
  options: <Map<String, String>>[
    <String, String>{'optionId': 'A', 'text': '番茄工作法'},
    <String, String>{'optionId': 'B', 'text': '康奈尔笔记法'},
    <String, String>{'optionId': 'C', 'text': '费曼学习法'},
  ],
  correctOptionId: 'A',
);

const List<_Species> _species = <_Species>[_siegeLion, _studySpirit];

/// 一个按物种记录捕获的假后端：新账号 0 种 / 0 次，答对一只后附近出现下一只。
///
/// 地图、图鉴、背包、统计四处的数字都来自它，因此只要有一处没跟着共享状态
/// 刷新，下面的断言就会失败。
class _Server {
  _Server({this.wrongAnswer = false});

  final bool wrongAnswer;
  final Map<String, int> captures = <String, int>{};
  String? _challengeSpeciesId;
  final List<String> requests = <String>[];

  int get collectedSpecies => captures.length;
  int get totalCaptures => captures.values.fold(0, (sum, n) => sum + n);

  int count(String request) => requests.where((r) => r == request).length;

  MockClient get client => MockClient((request) async {
    final path = request.url.pathSegments.last;
    requests.add('${request.method} $path');
    return switch (path) {
      'summary' => envelope(_summaryJson()),
      'dex' => envelope(_dexJson()),
      'bag' => envelope(_bagJson()),
      'stats' => envelope(
        _statsJson(request.url.queryParameters['by'] ?? 'week'),
      ),
      'nearby' => envelope(_nearbyJson()),
      'challenge' => envelope(_challengeJson(_challengeSpecies(request.body))),
      'answer' => envelope(_answerJson(request.body)),
      _ => jsonResponse(<String, dynamic>{
        'code': 40401,
        'message': 'not found',
        'data': null,
      }, status: 404),
    };
  });

  _Species _challengeSpecies(String body) {
    final decoded = jsonDecode(body);
    final spawnId = decoded is Map ? decoded['spawnId'] as String? : null;
    final species = _species.firstWhere(
      (item) => item.spawnId == spawnId,
      orElse: () => _siegeLion,
    );
    _challengeSpeciesId = species.id;
    return species;
  }

  Map<String, dynamic> _answerJson(String body) {
    final species = _species.firstWhere(
      (item) => item.id == _challengeSpeciesId,
      orElse: () => _siegeLion,
    );
    final decoded = jsonDecode(body);
    final optionId = decoded is Map ? decoded['optionId'] as String? : null;
    final correct = !wrongAnswer && optionId == species.correctOptionId;
    if (!correct) {
      return <String, dynamic>{
        'challengeId': _challengeId,
        'requestId': '00000000-0000-4000-8000-000000000006',
        'result': 'WRONG',
        'speciesId': species.id,
      };
    }
    captures[species.id] = (captures[species.id] ?? 0) + 1;
    return <String, dynamic>{
      'challengeId': _challengeId,
      'requestId': '00000000-0000-4000-8000-000000000006',
      'result': 'CORRECT',
      'captureRecordId': '00000000-0000-4000-8000-000000000004',
      'speciesId': species.id,
    };
  }

  Map<String, dynamic> _summaryJson() => <String, dynamic>{
    'collectedSpeciesCount': collectedSpecies,
    'totalSpeciesCount': 8,
    'captureCount': totalCaptures,
  };

  Map<String, dynamic> _dexJson() => <String, dynamic>{
    'collectedSpeciesCount': collectedSpecies,
    'totalSpeciesCount': 8,
    'entries': <Map<String, dynamic>>[
      for (final species in _species)
        <String, dynamic>{
          'speciesId': species.id,
          'name': species.name,
          'catalogNumber': species.number,
          'description': species.id == 'siege_lion' ? '背着键盘穿过机房。' : '它守在图书馆入口。',
          'imageKey': 'assets/sprites/${species.id}.png',
          'count': captures[species.id] ?? 0,
          'firstCapturedAt': captures.containsKey(species.id)
              ? '2026-12-03T10:00:00Z'
              : null,
        },
    ],
  };

  Map<String, dynamic> _bagJson() => <String, dynamic>{
    'totalCount': totalCaptures,
    'speciesCount': collectedSpecies,
    'entries': <Map<String, dynamic>>[
      for (final species in _species)
        if ((captures[species.id] ?? 0) > 0)
          <String, dynamic>{
            'speciesId': species.id,
            'name': species.name,
            'count': captures[species.id],
          },
    ],
  };

  Map<String, dynamic> _nearbyJson() => <String, dynamic>{
    'items': <Map<String, dynamic>>[
      for (final species in _species)
        if (!captures.containsKey(species.id))
          <String, dynamic>{
            'spawnId': species.spawnId,
            'speciesId': species.id,
            'name': species.name,
            'iconKey': species.id,
            'distanceMeters': 12,
            'regionName': '图书馆',
            'latitude': 39.991863,
            'longitude': 116.309880,
          },
    ],
  };

  Map<String, dynamic> _challengeJson(_Species species) => <String, dynamic>{
    'challengeId': _challengeId,
    'spawnId': species.spawnId,
    'speciesId': species.id,
    'speciesName': species.name,
    'questionId': species.questionId,
    'questionText': species.questionText,
    'options': species.options,
    'expiresAt': '2026-12-03T10:05:00Z',
  };

  Map<String, dynamic> _statsJson(String by) {
    final items = switch (by) {
      'week' => <Map<String, dynamic>>[
        <String, dynamic>{
          'key': '2026-W50',
          'label': '第 50 周',
          'count': totalCaptures,
        },
      ],
      'region' => <Map<String, dynamic>>[
        <String, dynamic>{
          'key': 'library',
          'label': '图书馆',
          'count': totalCaptures,
        },
      ],
      'species' => <Map<String, dynamic>>[
        for (final species in _species)
          <String, dynamic>{
            'key': species.id,
            'label': species.name,
            'count': captures[species.id] ?? 0,
          },
      ],
      _ => <Map<String, dynamic>>[],
    };
    return <String, dynamic>{'by': by, 'total': totalCaptures, 'items': items};
  }
}

Future<void> _openStats(WidgetTester tester) async {
  final entry = find.text('收录统计（按周 / 区域 / 物种）');
  await tester.ensureVisible(entry);
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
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
    await _openStats(tester);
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

  testWidgets('新账号 0/0；捕获 1 只四处都是 1；再捕获不同物种后物种数 2', (tester) async {
    final server = _Server();
    final client = clientWith(server.client);
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: HomeShell(accountClient: client, nickname: '验收'),
      ),
    );
    await tester.pumpAndSettle();

    // 新账号：0 种 / 0 次，四处一致。
    expect(server.collectedSpecies, 0);
    expect(server.totalCaptures, 0);
    expect(find.text('收集 0 / 8'), findsOneWidget);
    await _tapTab(tester, '图鉴');
    expect(find.text('图鉴 0 / 8'), findsOneWidget);
    await _tapTab(tester, '我的精灵');
    expect(find.text('我的精灵 · 0 只'), findsOneWidget);
    await _tapTab(tester, '我的');
    expect(find.text('0 / 8'), findsOneWidget);
    await _openStats(tester);
    expect(find.text('还没有收录记录'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tapTab(tester, '地图');

    // 捕获第 1 只：攻城狮。
    await tester.tap(find.text('遇见攻城狮'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A  hello world'));
    await tester.pumpAndSettle();
    expect(find.text('成为伙伴了！'), findsOneWidget);
    await tester.tap(find.text('返回地图'));
    await tester.pumpAndSettle();
    expect(server.collectedSpecies, 1);
    expect(server.totalCaptures, 1);

    // 四处都是 1。
    expect(find.text('收集 1 / 8'), findsOneWidget);
    await _tapTab(tester, '图鉴');
    expect(find.text('图鉴 1 / 8'), findsOneWidget);
    await _tapTab(tester, '我的精灵');
    expect(find.text('我的精灵 · 1 只'), findsOneWidget);
    await _tapTab(tester, '我的');
    expect(find.text('1 / 8'), findsOneWidget);
    await _openStats(tester);
    expect(find.text('累计捕获 1 次 · 已收集 1/8 种'), findsOneWidget);
    await tester.tap(find.text('按物种'));
    await tester.pumpAndSettle();
    expect(find.text('攻城狮'), findsOneWidget);
    expect(find.text('自习精灵'), findsOneWidget);
    expect(find.text('1 次'), findsOneWidget);
    expect(find.text('0 次'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tapTab(tester, '地图');

    // 捕获第 2 只：不同物种（自习精灵）。
    expect(find.text('遇见自习精灵'), findsOneWidget);
    await tester.tap(find.text('遇见自习精灵'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A  番茄工作法'));
    await tester.pumpAndSettle();
    expect(find.text('成为伙伴了！'), findsOneWidget);
    await tester.tap(find.text('返回地图'));
    await tester.pumpAndSettle();
    expect(server.collectedSpecies, 2);
    expect(server.totalCaptures, 2);

    // 物种数 2，四处数字仍然一致。
    expect(find.text('收集 2 / 8'), findsOneWidget);
    await _tapTab(tester, '图鉴');
    expect(find.text('图鉴 2 / 8'), findsOneWidget);
    await _tapTab(tester, '我的精灵');
    expect(find.text('我的精灵 · 2 只'), findsOneWidget);
    await _tapTab(tester, '我的');
    expect(find.text('2 / 8'), findsOneWidget);
    await _openStats(tester);
    expect(find.text('累计捕获 2 次 · 已收集 2/8 种'), findsOneWidget);
    await tester.tap(find.text('按区域'));
    await tester.pumpAndSettle();
    expect(find.text('图书馆'), findsOneWidget);
    expect(find.text('2 次'), findsOneWidget);
    await tester.tap(find.text('按物种'));
    await tester.pumpAndSettle();
    expect(find.text('攻城狮'), findsOneWidget);
    expect(find.text('自习精灵'), findsOneWidget);
    expect(find.text('1 次'), findsNWidgets(2));

    // 三次启动/捕获各刷新一次共享状态；打开统计页和切 Tab 不额外请求。
    expect(server.count('GET summary'), 3);
    expect(server.count('GET dex'), 3);
    expect(server.count('GET bag'), 3);
    expect(server.count('GET stats'), 9);
    expect(
      server.requests.where((r) => r.startsWith('POST')).toList(),
      <String>[
        'POST challenge',
        'POST answer',
        'POST challenge',
        'POST answer',
      ],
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
