import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabitosake/data/database.dart';
import 'package:tabitosake/data/records.dart';
import 'package:tabitosake/data/visit_status.dart';

/// テスト用の今のデータ: 区間データは版 v1 → v2、今の区間は a〜d、引き継ぎ表に古い区間 r
const _data = DataVersions(rail: 'v2', areas: 'UEA2020');
final _segments = {
  for (final c in 'abcd'.split('')) 'seg_00000000000$c',
  'seg_00000000000f', // 引き継ぎ表の古い区間
};
const _areaIds = {'UEA2020:01100', 'UEA2020:13100', 'UEA2020:11202'};
final _check = BackupCheck(
  railVersions: {'v1', 'v2'},
  segmentExists: _segments.contains,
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
  await store.toggleFlag('UEA2020:01100', VisitStatus.stayed);
  await store.setMemo('UEA2020:01100', '再訪したい');
  await store.toggleFlag('UEA2020:13100', VisitStatus.lived);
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
    expect(again.area('UEA2020:01100').top, VisitStatus.stayed);
    expect(again.area('UEA2020:01100').memo, '再訪したい');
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

  test('フラグの切り替えは保存され、元に戻せる', () async {
    final db = AppDatabase(NativeDatabase.memory());
    final store = await _seeded(db);

    await store.toggleFlag('UEA2020:11202', VisitStatus.passed); // 記録のない都市圏
    expect(
      store.areasByTopStatus()[VisitStatus.passed],
      contains('UEA2020:11202'),
    );
    expect(store.canUndo, isTrue);

    await store.undo();
    expect(store.area('UEA2020:11202').flags, isEmpty);
    expect(store.canUndo, isFalse);

    await store.setMemo('UEA2020:13100', ' また行きたい ');
    final reloaded = RecordsStore(db);
    await reloaded.load();
    expect(reloaded.area('UEA2020:13100').memo, 'また行きたい');
    expect(reloaded.area('UEA2020:13100').top, VisitStatus.lived);
    await db.close();
  });

  test('バックアップの書き出しと読み込みで記録が元どおりになる', () async {
    final db1 = AppDatabase(NativeDatabase.memory());
    final src = await _seeded(db1);
    await src.toggleFlag('UEA2020:11202', VisitStatus.walked);
    await src.setRidden(['seg_00000000000c'], true);
    final json = await src.exportJson(_data);

    final db2 = AppDatabase(NativeDatabase.memory());
    final dst = await _seeded(db2);
    await dst.toggleFlag('UEA2020:13100', VisitStatus.passed); // 読み込みで消える変更
    final r = await dst.importJson(json, _check);
    expect((r.areas, r.rides), (3, 3));
    expect((r.brokenAreas, r.brokenRides), (0, 0));
    expect(dst.area('UEA2020:11202').top, VisitStatus.walked);
    expect(dst.area('UEA2020:13100').flags, {VisitStatus.lived});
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
      expect((r.areas, r.brokenAreas), (2, 1));
      expect(store.area('UEA2020:13100').top, VisitStatus.lived);
      expect(store.area('UEA2025:13100').top, VisitStatus.walked);
      expect(store.area('UEA2020:99999').flags, isEmpty);
    });
  });

  group('形式の誤ったバックアップは読み込まず、今の記録を変えない', () {
    final cases = <String, String>{
      'JSON でない': '{"format":',
      '版が数でない': _backup(version: '1'),
      '新しい版': _backup(version: 2),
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
      '重複': _backup(
        rides: [_ride('seg_00000000000a'), _ride('seg_00000000000a')],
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
        expect(store.area('UEA2020:01100').memo, '再訪したい');
        await db.close();
      });
    }
  });
}
