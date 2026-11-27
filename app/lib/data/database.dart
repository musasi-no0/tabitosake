import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// 都市圏ごとの踏破記録。フラグは独立して持つ（docs/project-overview.md「踏破状況の定義」）。
/// area_id は版付き（例: UEA2020:13100）。都市圏データの版が変わっても行は消さない。
class AreaVisits extends Table {
  TextColumn get areaId => text()();
  BoolColumn get passed => boolean().withDefault(const Constant(false))();
  BoolColumn get alighted => boolean().withDefault(const Constant(false))();
  BoolColumn get walked => boolean().withDefault(const Constant(false))();
  BoolColumn get stayed => boolean().withDefault(const Constant(false))();
  BoolColumn get lived => boolean().withDefault(const Constant(false))();
  TextColumn get memo => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {areaId};
}

/// 乗車済みの鉄道区間。行があれば乗車済み。
class SegmentRides extends Table {
  TextColumn get segId => text()();

  /// 乗車日（分からなければ null）。R2 で入力できるようにする
  DateTimeColumn get riddenOn => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {segId};
}

/// 取り込み済みの印など、アプリの状態
class AppMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [AreaVisits, SegmentRides, AppMeta])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'tabitosake'));

  @override
  int get schemaVersion => 1;

  Future<String?> meta(String key) async => (await (select(
    appMeta,
  )..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setMeta(String key, String value) => into(appMeta)
      .insertOnConflictUpdate(AppMetaCompanion.insert(key: key, value: value));
}
