import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabitosake/data/expressway_graph.dart';
import 'package:tabitosake/data/line_graph.dart';

/// 甲IC ― 乙JCT ― 丙IC の第一道路と、乙JCT から丁IC への第二道路（都市高速）
const _graph = '''
{"source":"test","version":"e1","versions":["e0","e1"],
 "routes":[["第一道路","第一自動車道",1],["第二道路","第二高速道路",5]],
 "nodes":[["甲","IC",0,0],["乙","JCT",1,0],["丙","IC",2,0],["丁","IC",1,1]],
 "segments":[["hw_000000000001",[0],0,1,10.0,[]],["hw_000000000002",[0],1,2,5.0,[]],
             ["hw_000000000003",[1],1,3,3.0,[40]]],
 "retired":{"hw_00000000000f":[["hw_000000000001",900]]}}''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ExpresswayGraph g;
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'flutter/assets',
          (m) async => ByteData.sublistView(utf8.encode(_graph)),
        );
    g = await loadExpresswayGraph();
  });

  test('路線・区間・版を読む', () {
    expect(g.network, Network.expressway);
    expect(g.routes.map((r) => r.label), ['第一道路', '第二道路']);
    expect(g.routes[1].group, '都市高速道路');
    expect(g.routes[0].km, 15.0);
    expect(g.versions, {'e0', 'e1'});
    expect(g.retired['hw_00000000000f'], [('hw_000000000001', 900.0)]);
  });

  test('IC の間の経路と、路線の IC の並び', () {
    final r = g.routes[0];
    expect(g.path(r, '甲', '丙').map((s) => s.id), [
      'hw_000000000001',
      'hw_000000000002',
    ]);
    expect(g.stationsOf(r), ['甲', '乙', '丙']);
  });

  test('一覧は路線種別の順に並ぶ', () {
    final sorted = [...g.routes.reversed]..sort((a, b) => a.compareTo(b));
    expect(sorted.map((r) => r.name), ['第一道路', '第二道路']);
  });
}
