import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabitosake/data/database.dart';
import 'package:tabitosake/data/line_graph.dart';
import 'package:tabitosake/data/records.dart';
import 'package:tabitosake/data/visit_status.dart';

/// テスト用の今のデータ: 区間データは版 v1 → v2、今の区間は a〜d、引き継ぎ表に古い区間 r
const _data = DataVersions(rail: 'v2', expressway: 'e1', areas: 'UEA2020');
final _segments = {
  for (final c in 'abcd'.split('')) 'seg_00000000000$c',
  'seg_00000000000f', // 引き継ぎ表の古い区間
};
final _hwSegments = {'hw_00000000000a'};
const _areaIds = {'UEA2020:01100', 'UEA2020:13100', 'UEA2020:11202'};
final _check = BackupCheck(
  segments: {
    Network.rail: SegmentCheck(
      versions: {'v1', 'v2'},
      exists: _segments.contains,
    ),
    Network.expressway: SegmentCheck(
      versions: {'e1'},
      exists: _hwSegments.contains,
    ),
  },
  areaVersion: 'UEA2020',
  areaExists: _areaIds.contains,
);

/// バックアップの JSON を作る（data は書き出したときの版。null なら書かない）
String _backup({
  Object? data = const {'rail': 'v1', 'areas': 'UEA2020'},
  Object? areas = const [],
  Object? rides = const [],
  Object? version = 1,
}) => jsonEncode({
  'format': 'geometric-history-backup',
  'version': version,
  'data': ?data,
  'areas': areas,
  'rides': rides,
});

Map<String, Object?> _ride(String id) => {'seg_id': id, 'updated_at': null};

/// テスト用の記録を入れた RecordsStore を作る
Future<RecordsStore> _seeded(AppDatabase db) async {
  final store = RecordsStore(db);
  await store.load();
  await store.setStatus('UEA2020:01100', VisitStatus.stayed);
  await store.setMemo('UEA2020:01100', '再訪したい');
  await store.setStatus('UEA2020:13100', VisitStatus.lived);
  await store.setRidden(['seg_00000000000a', 'seg_00000000000b'], true);
  return store;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('記録は DB に保存され、読み込み直しても残る', () async {
    final db = AppDatabase(NativeDatabase.memory());
    await _seeded(db);
    final again = RecordsStore(db);
    await again.load();
    expect(again.status('UEA2020:01100'), VisitStatus.stayed);
    expect(again.memo('UEA2020:01100'), '再訪したい');
    expect(again.riddenSegments, {'seg_00000000000a', 'seg_00000000000b'});
    await db.close();
  });

  test('PoC（geometric-history）の形式名のバックアップも読み込める', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final store = RecordsStore(db);
    await store.load();
    final json = jsonEncode({
      ...jsonDecode(_backup(data: null, rides: [_ride('seg_00000000000a')]))
          as Map<String, dynamic>,
      'format': 'geometric-history-backup',
    });
    final r = await store.importJson(json, _check);
    expect(r.rides, 1);
    expect(store.riddenSegments, {'seg_00000000000a'});
    await db.close();
  });

  test('段階の変更は保存され、元に戻せる', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final store = await _seeded(db);

    await store.setStatus('UEA2020:11202', VisitStatus.passed); // 記録のない都市圏
    expect(
      store.areasByTopStatus()[VisitStatus.passed],
      contains('UEA2020:11202'),
    );
    expect(store.canUndo, isTrue);

    await store.undo();
    expect(store.status('UEA2020:11202'), isNull);
    expect(store.canUndo, isFalse);

    await store.setMemo('UEA2020:13100', ' また行きたい ');
    final reloaded = RecordsStore(db);
    await reloaded.load();
    expect(reloaded.memo('UEA2020:13100'), 'また行きたい');
    expect(reloaded.status('UEA2020:13100'), VisitStatus.lived);
    await db.close();
  });

  test('段階は1つだけ持ち、下の段階を選ぶと上の段階は外れる', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = RecordsStore(db);
    await store.load();
    await store.setStatus('PREF:13', VisitStatus.lived);
    await store.setStatus('PREF:13', VisitStatus.alighted);
    expect(store.status('PREF:13'), VisitStatus.alighted);
    await store.setStatus('PREF:13', null);
    expect(store.status('PREF:13'), isNull);
  });

  test('段階をまとめて変えられ、まとめて元に戻せる', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = RecordsStore(db);
    await store.load();
    await store.setStatus('PREF:13', VisitStatus.lived);
    await store.setMemo('PREF:13', 'メモ');
    await store.setStatus('PREF:27', VisitStatus.stayed);

    final ids = ['PREF:01', 'PREF:13', 'PREF:27'];
    expect(await store.setStatusMany(ids, VisitStatus.stayed), 2);
    expect(store.status('PREF:01'), VisitStatus.stayed);
    expect(store.status('PREF:13'), VisitStatus.stayed);
    expect(store.memo('PREF:13'), 'メモ'); // メモは残る

    // DB にも保存されている
    final reloaded = RecordsStore(db);
    await reloaded.load();
    expect(reloaded.status('PREF:01'), VisitStatus.stayed);

    await store.undo();
    expect(store.status('PREF:01'), isNull);
    expect(store.status('PREF:13'), VisitStatus.lived);
    expect(store.status('PREF:27'), VisitStatus.stayed);

    expect(await store.setStatusMany(ids, null), 2);
    expect(store.status('PREF:27'), isNull);
  });

  test('複数の段階が付いた古い記録は、読み込むと一番上だけになる', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final store = RecordsStore(db);
    final r = await store.importJson(
      _backup(
        areas: [
          {
            'area_id': 'UEA2020:13100',
            'passed': true,
            'stayed': true,
            'memo': 'm',
          },
        ],
      ),
      _check,
    );
    expect(r.visits, 1);
    expect(store.status('UEA2020:13100'), VisitStatus.stayed);
    expect(store.memo('UEA2020:13100'), 'm');
    expect(store.canUndo, isFalse);
    // DB にも一番上だけが残る
    final reloaded = RecordsStore(db);
    await reloaded.load();
    expect(reloaded.status('UEA2020:13100'), VisitStatus.stayed);
  });

  group('乗車日', () {
    late AppDatabase db;
    late RecordsStore store;
    const a = 'seg_00000000000a', b = 'seg_00000000000b';
    const c = 'seg_00000000000c';
    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      store = RecordsStore(db);
      await store.load();
    });
    tearDown(() => db.close());

    test('乗車済みにするときに乗車日を付けられ、DB に残る（日付だけを持つ）', () async {
      await store.setRidden([a, b], true, on: DateTime(2025, 8, 1, 15, 30));
      expect(store.rideDate(a), DateTime(2025, 8, 1));
      final reloaded = RecordsStore(db);
      await reloaded.load();
      expect(reloaded.rideDate(b), DateTime(2025, 8, 1));
    });

    test('日付付きで記録すると記録が増え、初乗車日は一番古い日付（日付のない記録は消える）', () async {
      await store.setRidden([a], true); // 日付なし
      await store.setRidden([b], true, on: DateTime(2020, 1, 1));
      await store.setRidden([a, b, c], true, on: DateTime(2025, 8, 1));
      expect(store.rideDate(a), DateTime(2025, 8, 1));
      expect(store.ridesOf(a).length, 1); // 日付なしの記録は中身がなくなったので消えた
      expect(store.rideDate(b), DateTime(2020, 1, 1));
      expect(store.ridesOf(b).length, 2);
      expect(store.rideDate(c), DateTime(2025, 8, 1));
    });

    test('初乗車日を変えたり消したりでき、元に戻せる', () async {
      await store.setRidden([a], true, on: DateTime(2025, 8, 1));
      await store.setFirstRideDate(a, DateTime(2024, 5, 5));
      expect(store.rideDate(a), DateTime(2024, 5, 5));
      await store.undo();
      expect(store.rideDate(a), DateTime(2025, 8, 1));
      await store.setFirstRideDate(a, null);
      expect(store.rideDate(a), isNull);
      expect(store.isRidden(a), isTrue);
      // 乗車済みでない区間には付けない
      await store.setFirstRideDate(c, DateTime(2025, 8, 1));
      expect(store.isRidden(c), isFalse);
    });

    test('未乗に戻すと乗車日も消え、元に戻すと乗車日も戻る', () async {
      await store.setRidden([a, b], true, on: DateTime(2025, 8, 1));
      await store.setRidden([a, b], false);
      expect(store.rideDate(a), isNull);
      await store.undo();
      expect(store.isRidden(a), isTrue);
      expect(store.rideDate(a), DateTime(2025, 8, 1));
    });

    test('乗車日は書き出しと読み込みで元どおりになる', () async {
      await store.setRidden([a], true, on: DateTime(2025, 8, 1));
      await store.setRidden([b], true);
      final json = await store.exportJson(_data);
      final db2 = AppDatabase(NativeDatabase.memory());
      addTearDown(db2.close);
      final dst = RecordsStore(db2);
      await dst.load();
      await dst.importJson(json, _check);
      expect(dst.rideDate(a), DateTime(2025, 8, 1));
      expect(dst.isRidden(b), isTrue);
      expect(dst.rideDate(b), isNull);
    });
  });

  test('バックアップの書き出しと読み込みで記録が元どおりになる', () async {
    final db1 = AppDatabase(NativeDatabase.memory());
    final src = await _seeded(db1);
    await src.setStatus('UEA2020:11202', VisitStatus.walked);
    await src.setRidden(['seg_00000000000c'], true);
    final json = await src.exportJson(_data);

    final db2 = AppDatabase(NativeDatabase.memory());
    final dst = await _seeded(db2);
    await dst.setStatus('UEA2020:13100', VisitStatus.passed); // 読み込みで消える変更
    final r = await dst.importJson(json, _check);
    expect((r.visits, r.rides), (3, 3));
    expect((r.brokenAreas, r.brokenRides), (0, 0));
    expect(dst.status('UEA2020:11202'), VisitStatus.walked);
    expect(dst.status('UEA2020:13100'), VisitStatus.lived);
    expect(dst.riddenSegments, {
      'seg_00000000000a',
      'seg_00000000000b',
      'seg_00000000000c',
    });
    expect(dst.canUndo, isFalse);

    expect(
      () => dst.importJson('{"format":"other"}', _check),
      throwsFormatException,
    );
    await db1.close();
    await db2.close();
  });

  group('バックアップの読み込みで ID を確かめる', () {
    late AppDatabase db;
    late RecordsStore store;
    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      store = RecordsStore(db);
      await store.load();
    });
    tearDown(() => db.close());

    test('版が履歴にあれば、今の区間にも引き継ぎ表にもない区間は除く', () async {
      final r = await store.importJson(
        _backup(
          rides: [
            _ride('seg_00000000000a'),
            _ride('seg_00000000000f'), // 引き継ぎ表にある
            _ride('seg_0000000000ee'), // どこにもない
          ],
        ),
        _check,
      );
      expect((r.rides, r.brokenRides), (2, 1));
      expect(store.riddenSegments, {'seg_00000000000a', 'seg_00000000000f'});
    });

    test('高速道路の区間は高速道路の版で確かめ、鉄道の区間と一緒に取り込む', () async {
      final r = await store.importJson(
        _backup(
          data: {'rail': 'v1', 'expressway': 'e1', 'areas': 'UEA2020'},
          rides: [
            _ride('seg_00000000000a'),
            _ride('hw_00000000000a'),
            _ride('hw_0000000000ee'), // 高速道路の今の区間にない
          ],
        ),
        _check,
      );
      expect((r.rides, r.brokenRides), (2, 1));
      expect(store.riddenSegments, {'seg_00000000000a', 'hw_00000000000a'});
    });

    test('高速道路の版がないバックアップ（高速道路を加える前）でも、鉄道の区間は確かめる', () async {
      final r = await store.importJson(
        _backup(rides: [_ride('seg_0000000000ee'), _ride('hw_0000000000ee')]),
        _check,
      );
      // 鉄道は版 v1 が履歴にあるので壊れたIDとして除き、高速道路は版が分からないので残す
      expect((r.rides, r.brokenRides), (1, 1));
      expect(store.riddenSegments, {'hw_0000000000ee'});
    });

    test('版が分からなければ、知らない区間も残す', () async {
      for (final data in [
        {'rail': 'v9', 'areas': 'UEA2020'}, // 新しいアプリで書き出した
        null, // 版の記録がない古いバックアップ
      ]) {
        final r = await store.importJson(
          _backup(data: data, rides: [_ride('seg_0000000000ee')]),
          _check,
        );
        expect((r.rides, r.brokenRides), (1, 0));
        expect(store.riddenSegments, {'seg_0000000000ee'});
      }
    });

    test('今の版の都市圏IDで一覧にないものは除き、ほかの版の ID は残す', () async {
      final r = await store.importJson(
        _backup(
          areas: [
            {'area_id': 'UEA2020:13100', 'lived': true},
            {'area_id': 'UEA2020:99999', 'walked': true}, // 今の版にない
            {'area_id': 'UEA2025:13100', 'walked': true}, // ほかの版
          ],
        ),
        _check,
      );
      expect((r.visits, r.brokenAreas), (2, 1));
      expect(store.status('UEA2020:13100'), VisitStatus.lived);
      expect(store.status('UEA2025:13100'), VisitStatus.walked);
      expect(store.status('UEA2020:99999'), isNull);
    });

    test('都道府県の記録は PREF:01〜PREF:47 だけを取り込み、都市圏とは別に持つ', () async {
      final r = await store.importJson(
        _backup(
          areas: [
            {'area_id': 'PREF:13', 'stayed': true},
            {'area_id': 'PREF:01', 'passed': true},
            {'area_id': 'PREF:48', 'walked': true}, // 範囲外
            {'area_id': 'PREF:1', 'walked': true}, // 桁が違う
            {'area_id': 'UEA2020:13100', 'lived': true},
          ],
        ),
        _check,
      );
      expect((r.visits, r.brokenAreas), (3, 2));
      expect(store.status('PREF:13'), VisitStatus.stayed);
      expect(store.status('PREF:01'), VisitStatus.passed);
      expect(store.status('UEA2020:13100'), VisitStatus.lived);
      expect(store.status('PREF:48'), isNull);
    });
  });

  group('形式の誤ったバックアップは読み込まず、今の記録を変えない', () {
    final cases = <String, String>{
      'JSON でない': '{"format":',
      '版が数でない': _backup(version: '1'),
      '新しい版': _backup(version: 3),
      '一覧でない': _backup(rides: {'seg_id': 'seg_00000000000a'}),
      '記録が Map でない': _backup(rides: ['seg_00000000000a']),
      '区間IDの形式': _backup(rides: [_ride('../../etc')]),
      '区間IDが文字列でない': _backup(
        rides: [
          {'seg_id': 1},
        ],
      ),
      '都市圏IDの形式': _backup(
        areas: [
          {'area_id': "UEA2020:13100' OR 1=1"},
        ],
      ),
      // 乗車の記録は1区間に複数ありうるが、地域ごとの記録（版1）とメモは1地域に1つ
      '重複': _backup(
        areas: [
          {'area_id': 'UEA2020:13100', 'lived': true},
          {'area_id': 'UEA2020:13100', 'walked': true},
        ],
      ),
      '旅行にない trip_id': _backup(
        rides: [
          {
            'seg_id': 'seg_00000000000a',
            'trip_id': 'trip_00000000-0000-0000-0000-000000000000',
          },
        ],
      ),
      'フラグの型': _backup(
        areas: [
          {'area_id': 'UEA2020:13100', 'lived': 'yes'},
        ],
      ),
      'メモの型': _backup(
        areas: [
          {'area_id': 'UEA2020:13100', 'memo': 1},
        ],
      ),
      'メモが長すぎる': _backup(
        areas: [
          {
            'area_id': 'UEA2020:13100',
            'memo': 'あ' * (RecordsStore.maxMemoLength + 1),
          },
        ],
      ),
      '日時': _backup(
        rides: [
          {'seg_id': 'seg_00000000000a', 'updated_at': '昨日'},
        ],
      ),
      '件数が多すぎる': _backup(
        rides: List.filled(
          RecordsStore.maxBackupEntries + 1,
          _ride('seg_00000000000a'),
        ),
      ),
      '大きすぎる': ' ' * (RecordsStore.maxBackupBytes + 1),
    };
    for (final MapEntry(key: name, value: json) in cases.entries) {
      test(name, () async {
        final db = AppDatabase(NativeDatabase.memory());
        final store = await _seeded(db);
        await expectLater(
          store.importJson(json, _check),
          throwsFormatException,
        );
        expect(store.riddenSegments, {'seg_00000000000a', 'seg_00000000000b'});
        expect(store.memo('UEA2020:01100'), '再訪したい');
        await db.close();
      });
    }
  });
}
