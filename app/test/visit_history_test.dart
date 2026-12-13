import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabitosake/data/database.dart';
import 'package:tabitosake/data/line_graph.dart';
import 'package:tabitosake/data/records.dart';
import 'package:tabitosake/data/visit_status.dart';

/// テスト用の地域: 岩手県（PREF:03）に中心都市がある盛岡・一関都市圏、宮城県（PREF:04）の仙台都市圏
const _morioka = 'UEA2020:03201';
const _ichinoseki = 'UEA2020:03209';
const _sendai = 'UEA2020:04100';
const _iwate = 'PREF:03';
const _miyagi = 'PREF:04';

final _check = BackupCheck(
  segments: {
    Network.rail: SegmentCheck(versions: const {}, exists: (_) => true),
  },
  areaVersion: 'UEA2020',
  areaExists: {_morioka, _ichinoseki, _sendai}.contains,
);

Future<(AppDatabase, RecordsStore)> _open() async {
  final db = AppDatabase(NativeDatabase.memory());
  final store = RecordsStore(db);
  await store.load();
  store.setAreaParents({
    _morioka: _iwate,
    _ichinoseki: _iwate,
    _sendai: _miyagi,
  });
  return (db, store);
}

void main() {
  test('都市圏の記録で、中心都市の都道府県の段階が上がる（ほかの都道府県は変わらない）', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(_iwate, VisitStatus.passed);
    await store.setStatus(_morioka, VisitStatus.stayed);
    expect(store.status(_iwate), VisitStatus.stayed);
    expect(store.status(_miyagi), isNull);
    // 都道府県の記録は変えない（計算で合わせる）
    expect(store.visitsOf(_iwate).single.status, VisitStatus.passed);
    expect(
      store.areasByTopStatus()[VisitStatus.stayed],
      containsAll([_iwate, _morioka]),
    );
    await store.setStatus(_morioka, null);
    expect(store.status(_iwate), VisitStatus.passed);
  });

  test('都道府県の段階は、都市圏の段階より下にできない（下限と理由）', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(_morioka, VisitStatus.stayed);
    await store.setStatus(_ichinoseki, VisitStatus.walked);
    final f = store.floorOf(_iwate);
    expect(f.status, VisitStatus.stayed);
    expect(f.childAreas, [_morioka]);
    await store.setStatus(_iwate, VisitStatus.passed);
    expect(store.status(_iwate), VisitStatus.stayed);
  });

  test('段階のボタンは日付のない記録を1つだけ持ち、もう一度押すと消える', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(_sendai, VisitStatus.passed);
    await store.setStatus(_sendai, VisitStatus.stayed);
    expect(store.visitsOf(_sendai).single.status, VisitStatus.stayed);
    expect(store.quickVisit(_sendai)?.status, VisitStatus.stayed);
    await store.setStatus(_sendai, null);
    expect(store.status(_sendai), isNull);
    await store.undo();
    expect(store.status(_sendai), VisitStatus.stayed);
  });

  test('段階を上げても、前の段階の日付付きの記録はそのまま残る（下限になる）', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(
      _sendai,
      VisitStatus.stayed,
      date: DateTime(2010, 1, 1, 9),
    );
    expect(store.visitsOf(_sendai).single.date, DateTime(2010, 1, 1));
    await store.setStatus(_sendai, VisitStatus.lived);
    expect(store.status(_sendai), VisitStatus.lived);
    expect(store.visitsOf(_sendai).length, 2);
    expect(store.floorOf(_sendai).status, VisitStatus.stayed);
    expect(store.reachedVisit(_sendai)?.date, isNull); // 居住になった日はまだない
    await store.setReachedDate(_sendai, DateTime(2013, 10, 7));
    expect(store.reachedVisit(_sendai)?.date, DateTime(2013, 10, 7));
    expect(store.quickVisit(_sendai), isNull); // 日付が付いたので日付なしの記録ではなくなった
  });

  test('前の日付の記録を足すと「その段階になった日」が自動で変わり、前の記録も残る', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(
      _sendai,
      VisitStatus.lived,
      date: DateTime(2013, 10, 7),
    );
    await store.addVisit(
      _sendai,
      VisitStatus.lived,
      date: DateTime(2005, 4, 1),
    );
    expect(store.reachedVisit(_sendai)?.date, DateTime(2005, 4, 1));
    expect(store.visitsOf(_sendai).map((v) => v.date), [
      DateTime(2013, 10, 7),
      DateTime(2005, 4, 1),
    ]);
    await store.undo();
    expect(store.reachedVisit(_sendai)?.date, DateTime(2013, 10, 7));
  });

  test('日付付きの記録を足すと、段階がそれ以下の日付のない記録は消える', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(_sendai, VisitStatus.walked);
    await store.addVisit(
      _sendai,
      VisitStatus.passed,
      date: DateTime(2020, 1, 1),
    );
    expect(store.quickVisit(_sendai)?.status, VisitStatus.walked); // 上の段階なので残す
    await store.addVisit(
      _sendai,
      VisitStatus.stayed,
      date: DateTime(2021, 1, 1),
    );
    expect(store.quickVisit(_sendai), isNull);
    expect(
      store.hasVisitOn(_sendai, VisitStatus.stayed, DateTime(2021, 1, 1)),
      isTrue,
    );
  });

  test('記録とメモは書き出しと読み込みで元どおりになり、版1のバックアップも読める', () async {
    final (db1, src) = await _open();
    addTearDown(db1.close);
    await src.addVisit(
      _morioka,
      VisitStatus.stayed,
      date: DateTime(2026, 8, 1),
      memo: '東東北',
    );
    await src.setStatus(_sendai, VisitStatus.walked);
    await src.setMemo(_sendai, '再訪');
    final json = await src.exportJson(
      const DataVersions(rail: 'v1', expressway: 'e1', areas: 'UEA2020'),
    );
    final (db2, dst) = await _open();
    addTearDown(db2.close);
    final r = await dst.importJson(json, _check);
    expect((r.visits, r.notes), (2, 1));
    expect(dst.visitsOf(_morioka).single.memo, '東東北');
    expect(dst.memo(_sendai), '再訪');
    expect(dst.status(_iwate), VisitStatus.stayed);

    // 版1: 地域ごとの段階フラグ・訪問日、訪問の履歴
    final v1 = await dst.importJson(
      '{"format":"tabitosake-backup","version":1,'
      '"areas":[{"area_id":"$_sendai","stayed":true,"memo":"m","visited_on":"2010-04-01T00:00:00.000"}],'
      '"visits":[{"area_id":"$_sendai","status":"lived","visited_on":"2013-10-07T00:00:00.000"}]}',
      _check,
    );
    expect(v1.visits, 2);
    expect(dst.status(_sendai), VisitStatus.lived);
    expect(dst.memo(_sendai), 'm');
    expect(dst.visitsOf(_sendai).map((v) => v.date), [
      DateTime(2013, 10, 7),
      DateTime(2010, 4, 1),
    ]);
  });

  test('段階の読めない記録のバックアップは読み込まない', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    expect(
      () => store.importJson(
        '{"format":"tabitosake-backup","version":2,'
        '"visits":[{"area_id":"$_sendai","status":"flew"}]}',
        _check,
      ),
      throwsFormatException,
    );
  });

  test('版4の DB を開くと、記録を新しい表に移す（地図の記録・履歴・メモ）', () async {
    final db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE area_visits (area_id TEXT NOT NULL PRIMARY KEY, '
            'passed INTEGER NOT NULL DEFAULT 0, alighted INTEGER NOT NULL DEFAULT 0, '
            'walked INTEGER NOT NULL DEFAULT 0, stayed INTEGER NOT NULL DEFAULT 0, '
            'lived INTEGER NOT NULL DEFAULT 0, memo TEXT NOT NULL DEFAULT \'\', '
            'visited_on INTEGER NULL, updated_at INTEGER NOT NULL)',
          );
          raw.execute(
            'CREATE TABLE segment_rides (seg_id TEXT NOT NULL PRIMARY KEY, '
            'ridden_on INTEGER NULL, updated_at INTEGER NOT NULL)',
          );
          raw.execute(
            'CREATE TABLE app_meta ("key" TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL)',
          );
          raw.execute(
            'CREATE TABLE visit_records (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
            'area_id TEXT NOT NULL, status TEXT NOT NULL, visited_on INTEGER NULL, '
            'memo TEXT NOT NULL DEFAULT \'\', trip_id INTEGER NULL, updated_at INTEGER NOT NULL)',
          );
          raw.execute(
            'CREATE TABLE ride_records (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
            'seg_id TEXT NOT NULL, ridden_on INTEGER NULL, memo TEXT NOT NULL DEFAULT \'\', '
            'trip_id INTEGER NULL, updated_at INTEGER NOT NULL)',
          );
          // 2013-10-07（ローカル時刻の秒）
          final d = DateTime(2013, 10, 7).millisecondsSinceEpoch ~/ 1000;
          raw.execute(
            "INSERT INTO area_visits (area_id, lived, stayed, memo, visited_on, updated_at) "
            "VALUES ('$_sendai', 1, 1, '住んでいた', $d, 0)",
          );
          raw.execute(
            "INSERT INTO area_visits (area_id, memo, updated_at) VALUES ('$_morioka', 'メモだけ', 0)",
          );
          raw.execute(
            "INSERT INTO visit_records (area_id, status, updated_at) VALUES ('$_sendai', 'passed', 0)",
          );
          raw.execute(
            "INSERT INTO segment_rides (seg_id, ridden_on, updated_at) VALUES ('seg_00000000000a', $d, 0)",
          );
          raw.execute(
            "INSERT INTO ride_records (seg_id, ridden_on, memo, updated_at) VALUES ('seg_00000000000a', $d, '2回目', 0)",
          );
          raw.execute('PRAGMA user_version = 4');
        },
      ),
    );
    addTearDown(db.close);
    final store = RecordsStore(db);
    await store.load();
    expect(store.status(_sendai), VisitStatus.lived);
    expect(store.reachedVisit(_sendai)?.date, DateTime(2013, 10, 7));
    expect(store.visitsOf(_sendai).length, 2);
    expect(store.memo(_sendai), '住んでいた');
    expect(store.memo(_morioka), 'メモだけ');
    expect(store.status(_morioka), isNull);
    expect(store.ridesOf('seg_00000000000a').length, 2);
    expect(store.rideDate('seg_00000000000a'), DateTime(2013, 10, 7));
    // 古い表は消えている
    final old = await db
        .customSelect(
          "SELECT COUNT(*) AS n FROM sqlite_master WHERE name IN (?, ?, ?, ?)",
          variables: [
            Variable.withString('area_visits'),
            Variable.withString('segment_rides'),
            Variable.withString('visit_records'),
            Variable.withString('ride_records'),
          ],
        )
        .getSingle();
    expect(old.read<int>('n'), 0);
  });

  test('版1の DB からも移せる', () async {
    final db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE area_visits (area_id TEXT NOT NULL PRIMARY KEY, '
            'passed INTEGER NOT NULL DEFAULT 0, alighted INTEGER NOT NULL DEFAULT 0, '
            'walked INTEGER NOT NULL DEFAULT 0, stayed INTEGER NOT NULL DEFAULT 0, '
            'lived INTEGER NOT NULL DEFAULT 0, memo TEXT NOT NULL DEFAULT \'\', '
            'updated_at INTEGER NOT NULL)',
          );
          raw.execute(
            'CREATE TABLE segment_rides (seg_id TEXT NOT NULL PRIMARY KEY, '
            'ridden_on INTEGER NULL, updated_at INTEGER NOT NULL)',
          );
          raw.execute(
            'CREATE TABLE app_meta ("key" TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL)',
          );
          raw.execute(
            "INSERT INTO area_visits (area_id, walked, updated_at) VALUES ('$_sendai', 1, 0)",
          );
          raw.execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(db.close);
    final store = RecordsStore(db);
    await store.load();
    expect(store.status(_sendai), VisitStatus.walked);
    expect(store.quickVisit(_sendai), isNotNull);
  });
}
