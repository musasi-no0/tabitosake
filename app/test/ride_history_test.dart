import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabitosake/data/database.dart';
import 'package:tabitosake/data/line_graph.dart';
import 'package:tabitosake/data/records.dart';

const _a = 'seg_00000000000a';
const _b = 'seg_00000000000b';
const _c = 'seg_00000000000c';
const _hw = 'hw_00000000000a';

final _check = BackupCheck(
  segments: {
    Network.rail: SegmentCheck(versions: const {}, exists: (_) => true),
    Network.expressway: SegmentCheck(versions: const {}, exists: (_) => true),
  },
  areaVersion: 'UEA2020',
  areaExists: (_) => true,
);

Future<(AppDatabase, RecordsStore)> _open() async {
  final db = AppDatabase(NativeDatabase.memory());
  final store = RecordsStore(db);
  await store.load();
  return (db, store);
}

void main() {
  test('記録が1つでもあれば乗車済み。初乗車日は一番古い日付で、前の日付を足すと自動で変わる', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setRidden([_a], true, on: DateTime(2020, 5, 1));
    await store.addRide(_a, date: DateTime(2022, 3, 3), memo: '帰省');
    expect(store.rideDate(_a), DateTime(2020, 5, 1));
    await store.addRide(_a, date: DateTime(2015, 8, 1));
    expect(store.rideDate(_a), DateTime(2015, 8, 1));
    expect(store.ridesOf(_a).map((r) => r.date), [
      DateTime(2022, 3, 3),
      DateTime(2020, 5, 1),
      DateTime(2015, 8, 1),
    ]);
    expect(store.ridesOf(_a).first.memo, '帰省');
  });

  test('未乗に戻すと地図の記録をすべて消し、元に戻すとすべて戻る', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setRidden([_a, _b], true, on: DateTime(2021, 7, 7));
    await store.setRidden([_a, _b], true, on: DateTime(2022, 1, 1));
    await store.setRidden([_a, _b], false);
    expect(store.isRidden(_a), isFalse);
    expect(store.ridesOf(_b), isEmpty);
    await store.undo();
    expect(store.ridesOf(_a).length, 2);
  });

  test('同じ日の記録は2回作らない。日付付きの記録ができたら日付のない記録は消える', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setRidden([_a], true);
    expect(store.ridesOf(_a).single.date, isNull);
    final d = DateTime(2021, 7, 7);
    await store.setRidden([_a, _b], true, on: d);
    await store.setRidden([_a, _b], true, on: DateTime(2021, 7, 7, 12));
    expect(store.ridesOf(_a).single.date, d);
    expect(store.ridesOf(_b).single.date, d);
    expect(store.hasRideOn(_a, d), isTrue);
    // 乗車済みの区間に日付なしで「乗車済みにする」を押しても増えない
    await store.setRidden([_a], true);
    expect(store.ridesOf(_a).length, 1);
  });

  test('記録をまとめて消すと、残りの記録で乗車済み・初乗車日が決まる', () async {
    final (db, store) = await _open();
    addTearDown(db.close);
    await store.setRidden([_c], true, on: DateTime(2015, 1, 1));
    await store.addRide(_c, date: DateTime(2016, 1, 1));
    await store.addRide(_c, date: DateTime(2017, 1, 1));
    final older = store.ridesOf(_c).where((r) => r.date!.year < 2017);
    await store.deleteRides(older.map((r) => r.id));
    expect(store.rideDate(_c), DateTime(2017, 1, 1));
    expect(store.isRidden(_c), isTrue);
  });

  test('乗車・走行の記録は書き出しと読み込みで元どおりになり、版1も読める', () async {
    final (db1, src) = await _open();
    addTearDown(db1.close);
    await src.setRidden([_a, _hw], true);
    await src.addRide(_a, date: DateTime(2023, 1, 2), memo: 'メモ');
    await src.addRide(_hw, date: DateTime(2024, 3, 4));
    final json = await src.exportJson(
      const DataVersions(rail: 'v1', expressway: 'e1', areas: 'UEA2020'),
    );
    final (db2, dst) = await _open();
    addTearDown(db2.close);
    final r = await dst.importJson(json, _check);
    expect(r.rides, 2); // 日付なしの記録は日付付きの記録ができたときに消えている
    expect(dst.ridesOf(_a).single.memo, 'メモ');
    expect(dst.rideDate(_hw), DateTime(2024, 3, 4));

    final v1 = await dst.importJson(
      '{"format":"tabitosake-backup","version":1,'
      '"rides":[{"seg_id":"$_b","ridden_on":"2020-05-01T00:00:00.000"}],'
      '"ride_history":[{"seg_id":"$_b","ridden_on":"2022-02-02T00:00:00.000","memo":"2回目"}]}',
      _check,
    );
    expect(v1.rides, 2);
    expect(dst.rideDate(_b), DateTime(2020, 5, 1));
    expect(dst.ridesOf(_b).first.memo, '2回目');
  });
}
