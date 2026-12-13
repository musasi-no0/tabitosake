import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tabitosake/areas/region_sheet.dart';
import 'package:tabitosake/data/areas.dart';
import 'package:tabitosake/data/database.dart';
import 'package:tabitosake/data/records.dart';
import 'package:tabitosake/data/visit_status.dart';

const _assets = {
  'assets/data/prefectures.json': '{"prefectures":[{"area_id":"PREF:09","code":"09","name":"栃木県","bbox":[139,36,140,37]}]}',
  'assets/data/uea2020_areas.json':
      '{"version":"UEA2020","areas":[{"area_id":"UEA2020:09201","short_name":"宇都宮",'
      '"class":"MEA","rep_name":"宇都宮市","center_names":"宇都宮市","member_count":1,'
      '"pref":"09","prefs":["09"],"bbox":[139,36,140,37]}]}',
};

void main() {
  testWidgets('都市圏の操作を元に戻したときも、都道府県の段階が戻ったことを出す', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (m) async => ByteData.sublistView(
        utf8.encode(_assets[utf8.decode(m!.buffer.asUint8List())]!),
      ),
    );
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = RecordsStore(db);
    late AreaIndex areas;
    late PrefectureIndex prefs;
    await tester.runAsync(() async {
      areas = await AreaIndex.load();
      prefs = await PrefectureIndex.load();
      await store.load();
      store.setAreaParents({'UEA2020:09201': 'PREF:09'});
      await store.setStatus('PREF:09', VisitStatus.stayed);
      store.forgetUndo();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RegionSheet(
            region: areas.areas.single,
            store: store,
            areas: areas,
            prefectures: prefs,
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('居住'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(find.textContaining('栃木県も「居住」'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('元に戻す'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(store.status('PREF:09'), VisitStatus.stayed);
    expect(find.textContaining('栃木県は「宿泊」に戻りました'), findsOneWidget);
  });

  testWidgets('記録がなければ、選んでおいた訪問日を付けて記録し、記録があれば欄でその日付を直す', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (m) async => ByteData.sublistView(
        utf8.encode(_assets[utf8.decode(m!.buffer.asUint8List())]!),
      ),
    );
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = RecordsStore(db);
    late AreaIndex areas;
    late PrefectureIndex prefs;
    await tester.runAsync(() async {
      areas = await AreaIndex.load();
      prefs = await PrefectureIndex.load();
      await store.load();
    });
    final sheet = RegionSheet(
      region: areas.areas.single,
      store: store,
      areas: areas,
      prefectures: prefs,
    );
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: sheet)));
    expect(find.textContaining('記録するときの訪問日'), findsOneWidget);
    // 日付を選ぶ画面は出さず、状態に直接入れる（DateField の onChanged と同じ）
    final state = tester.state(find.byType(RegionSheet));
    (state as dynamic).setDateForTest(DateTime(2020, 5, 1));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('居住'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    const id = 'UEA2020:09201';
    expect(store.area(id).top, VisitStatus.lived);
    expect(store.area(id).date, DateTime(2020, 5, 1));
    expect(store.visitsOf(id), isEmpty);
    // 記録ができたので、欄はその記録の訪問日になる
    expect(find.text('訪問日: 2020年5月1日'), findsOneWidget);

    // 段階を変えても訪問日は残り、欄から直せ、未踏にすると消える
    await tester.runAsync(() => store.setStatus(id, VisitStatus.stayed));
    expect(store.area(id).date, DateTime(2020, 5, 1));
    await tester.runAsync(() => store.setVisitDate(id, DateTime(2021, 1, 2)));
    expect(store.area(id).date, DateTime(2021, 1, 2));
    await tester.runAsync(() => store.setStatus(id, null));
    expect(store.area(id).date, isNull);
  });
}
