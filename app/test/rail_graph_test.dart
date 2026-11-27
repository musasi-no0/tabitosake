import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabitosake/data/rail_graph.dart';

/// A ― B ― C ― D の本線と、C から分かれる E への支線
const _graph = '''
{"source":"test","routes":[["テスト鉄道","本線","N02-24"]],
 "nodes":[["A",0,0],["B",1,0],["C",2,0],["D",3,0],["E",2,1],["",2.5,0]],
 "segments":[["s1",0,0,1,1.0],["s2",0,1,2,1.0],["s3",0,2,5,0.5],["s4",0,5,3,0.5],["s5",0,2,4,2.0]]}''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RailGraph g;
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'flutter/assets',
          (m) async => ByteData.sublistView(utf8.encode(_graph)),
        );
    g = await RailGraph.load();
  });

  test('2駅の間の経路（分岐点をまたぐ）', () {
    final r = g.routes.single;
    expect(g.path(r, 'A', 'D').map((s) => s.id), ['s1', 's2', 's3', 's4']);
    expect(g.path(r, 'D', 'E').map((s) => s.id), ['s4', 's3', 's5']);
    expect(g.path(r, 'A', 'A'), isEmpty);
    expect(g.path(r, 'A', 'Z'), isEmpty);
  });

  test('駅は線路に沿った順に並ぶ', () {
    expect(g.stationsOf(g.routes.single), ['A', 'B', 'C', 'D', 'E']);
  });

  test('路線の延長と乗車済みの延長', () {
    final r = g.routes.single;
    expect(r.km, 5.0);
    expect(r.riddenKm({'s1', 's5'}), 3.0);
  });
}
