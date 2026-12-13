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
    // 都道府県の手早い記録は変えない（計算で合わせる）
    expect(store.area(_iwate).top, VisitStatus.passed);
    expect(
      store.areasByTopStatus()[VisitStatus.stayed],
      containsAll([_iwate, _morioka]),
    );

    // 都市圏の記録を戻すと、都道府県も手早い記録の段階に戻る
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
    expect(f.childAreas, [_morioka]); // 下限と同じ段階の都市圏だけ
    expect(f.visits, isEmpty);
    // 手早い記録を下げても、地図の色は下限のまま
    await store.setStatus(_iwate, VisitStatus.passed);
    expect(store.status(_iwate), VisitStatus.stayed);
  });

  test('訪問の履歴を足すと段階が上がり、消すと戻る。元に戻せる', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(_sendai, VisitStatus.passed);
    final v = await store.addVisit(
      _sendai,
      VisitStatus.stayed,
      date: DateTime(2026, 8, 1, 15, 30),
      memo: ' 出張 ',
    );
    expect(v.date, DateTime(2026, 8, 1)); // 日付だけを持つ
    expect(v.memo, '出張');
    expect(store.status(_sendai), VisitStatus.stayed);
    expect(store.status(_miyagi), VisitStatus.stayed);
    expect(store.floorOf(_sendai).visits.map((e) => e.id), [v.id]);

    await store.deleteVisit(v.id);
    expect(store.status(_sendai), VisitStatus.passed);
    expect(store.status(_miyagi), VisitStatus.passed);
    await store.undo();
    expect(store.status(_sendai), VisitStatus.stayed);

    // 読み込み直しても残る
    final again = RecordsStore(db);
    await again.load();
    expect(again.visitsOf(_sendai).single.memo, '出張');
  });

  test('履歴は新しい順で、日付のない記録は最後。直せる', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    final a = await store.addVisit(_sendai, VisitStatus.passed);
    final b = await store.addVisit(
      _sendai,
      VisitStatus.walked,
      date: DateTime(2020, 1, 1),
    );
    final c = await store.addVisit(
      _sendai,
      VisitStatus.alighted,
      date: DateTime(2025, 5, 5),
    );
    expect(store.visitsOf(_sendai).map((e) => e.id), [c.id, b.id, a.id]);
    await store.updateVisit(
      VisitEntry(
        id: b.id,
        areaId: _sendai,
        status: VisitStatus.lived,
        date: DateTime(2020, 1, 1),
      ),
    );
    expect(store.status(_sendai), VisitStatus.lived);
    await store.undo();
    expect(store.status(_sendai), VisitStatus.walked);
  });

  test('訪問の履歴は書き出しと読み込みで元どおりになり、古いバックアップ（履歴なし）も読める', () async {
    final (db1, src) = await _open();
    addTearDown(db1.close);
    await src.addVisit(
      _morioka,
      VisitStatus.stayed,
      date: DateTime(2026, 8, 1),
      memo: '東東北',
    );
    await src.addVisit(_sendai, VisitStatus.walked);
    await src.setStatus(_sendai, VisitStatus.lived, date: DateTime(2010, 4, 1));
    final json = await src.exportJson(
      const DataVersions(rail: 'v1', expressway: 'e1', areas: 'UEA2020'),
    );

    final (db2, dst) = await _open();
    addTearDown(db2.close);
    await dst.addVisit(_sendai, VisitStatus.lived); // 読み込みで消える
    final r = await dst.importJson(json, _check);
    expect(r.visits, 2);
    expect(dst.visitsOf(_morioka).single.date, DateTime(2026, 8, 1));
    expect(dst.visitsOf(_sendai).single.status, VisitStatus.walked);
    expect(dst.status(_iwate), VisitStatus.stayed);
    expect(dst.area(_sendai).date, DateTime(2010, 4, 1)); // 地図で付けた記録の訪問日

    final old = await dst.importJson(
      '{"format":"tabitosake-backup","version":1,"areas":[],"rides":[]}',
      _check,
    );
    expect(old.visits, 0);
    expect(dst.visitsOf(_morioka), isEmpty);
  });

  test('訪問日の付いた地図の記録を上げると、前の記録を履歴に移す。元に戻すと両方戻る', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(
      _sendai,
      VisitStatus.stayed,
      date: DateTime(2010, 1, 1),
    );
    await store.setStatus(_sendai, VisitStatus.lived);
    expect(store.area(_sendai).top, VisitStatus.lived);
    expect(store.area(_sendai).date, isNull); // 新しい段階になった日は改めて付ける
    final moved = store.visitsOf(_sendai).single;
    expect(
      (moved.status, moved.date),
      (VisitStatus.stayed, DateTime(2010, 1, 1)),
    );

    await store.undo();
    expect(store.area(_sendai).top, VisitStatus.stayed);
    expect(store.area(_sendai).date, DateTime(2010, 1, 1));
    expect(store.visitsOf(_sendai), isEmpty);
  });

  test('訪問日のない記録を上げても履歴は増えず、下げると書き換えるだけ（訪問日は残す）', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(_sendai, VisitStatus.passed);
    await store.setStatus(_sendai, VisitStatus.stayed);
    expect(store.visitsOf(_sendai), isEmpty);

    await store.setVisitDate(_sendai, DateTime(2020, 2, 2));
    await store.setStatus(_sendai, VisitStatus.walked); // 押し間違いを直す
    expect(store.visitsOf(_sendai), isEmpty);
    expect(store.area(_sendai).date, DateTime(2020, 2, 2));
  });

  test('訪問日を前の日付に書き直すと、前の訪問日を履歴に移す。まとめて元に戻せる', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(
      _sendai,
      VisitStatus.lived,
      date: DateTime(2013, 10, 7),
    );
    await store.runAsOne([
      () => store.addVisit(
        _sendai,
        VisitStatus.lived,
        date: DateTime(2005, 4, 1),
      ),
      () => store.rewriteVisitDate(_sendai, DateTime(2005, 4, 1)),
    ]);
    expect(store.area(_sendai).date, DateTime(2005, 4, 1));
    expect(store.visitsOf(_sendai).map((v) => v.date), [
      DateTime(2013, 10, 7),
      DateTime(2005, 4, 1),
    ]);

    await store.undo();
    expect(store.area(_sendai).date, DateTime(2013, 10, 7));
    expect(store.visitsOf(_sendai), isEmpty);
  });

  test('訪問日が空なら、書き直しても履歴は増えない', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setStatus(_sendai, VisitStatus.stayed);
    await store.rewriteVisitDate(_sendai, DateTime(2019, 3, 3));
    expect(store.area(_sendai).date, DateTime(2019, 3, 3));
    expect(store.visitsOf(_sendai), isEmpty);
  });

  test('段階の読めない履歴のバックアップは読み込まない', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    expect(
      () => store.importJson(
        '{"format":"tabitosake-backup","version":1,'
        '"visits":[{"area_id":"$_sendai","status":"flew"}]}',
        _check,
      ),
      throwsFormatException,
    );
  });

  test('版1の DB を開くと、履歴の表と訪問日の欄を足す', () async {
    final db = AppDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          // 版1の表（area_visits など）は drift が作り直さないので、版の番号だけを1にする。
          // 履歴の表がないことが、版2への移行で作られることの確かめになる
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
            "INSERT INTO area_visits (area_id, stayed, updated_at) VALUES ('$_sendai', 1, 0)",
          );
          raw.execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(db.close);
    final store = RecordsStore(db);
    await store.load();
    expect(store.status(_sendai), VisitStatus.stayed);
    await store.addVisit(_sendai, VisitStatus.lived);
    expect(store.status(_sendai), VisitStatus.lived);
    // 版3の訪問日の欄も足されている
    await store.setVisitDate(_sendai, DateTime(2020, 1, 1));
    final again = RecordsStore(db);
    await again.load();
    expect(again.area(_sendai).date, DateTime(2020, 1, 1));
    final n = await db
        .customSelect(
          'SELECT COUNT(*) AS n FROM visit_records WHERE area_id = ?',
          variables: [Variable.withString(_sendai)],
        )
        .getSingle();
    expect(n.read<int>('n'), 1);
  });
}
