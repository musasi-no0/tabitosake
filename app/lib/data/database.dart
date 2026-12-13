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

  /// 訪問日（日付だけ）。地図で付けた記録の日付で、分からなければ null（版3で追加）
  DateTimeColumn get visitedOn => dateTime().nullable()();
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

/// 地域（都道府県・都市圏）の訪問の履歴（S-3-4）。1つの地域にいくつでも持てる。
/// 地図で段階を選ぶだけの記録（手早い記録）は [AreaVisits] に持ち、こちらは日付や旅行の付いた記録。
/// 地図の色は、手早い記録と履歴のうち一番上の段階（docs/visit-history-design.md）
class VisitRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get areaId => text()();

  /// 段階（VisitStatus.key）
  TextColumn get status => text()();

  /// 訪問日（日付だけ）。覚えていなければ null
  DateTimeColumn get visitedOn => dateTime().nullable()();
  TextColumn get memo => text().withDefault(const Constant(''))();

  /// 旅行（旅行記を作るときに使う。今は常に null）
  IntColumn get tripId => integer().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
}

/// 取り込み済みの印など、アプリの状態
class AppMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [AreaVisits, SegmentRides, AppMeta, VisitRecords])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'tabitosake'));

  /// 1: 最初の版、2: 訪問の履歴（visit_records）を追加、3: 地図で付けた記録に訪問日（area_visits.visited_on）を追加
  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.createTable(visitRecords);
      if (from < 3) await m.addColumn(areaVisits, areaVisits.visitedOn);
    },
  );

  Future<String?> meta(String key) async => (await (select(
    appMeta,
  )..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setMeta(String key, String value) => into(appMeta)
      .insertOnConflictUpdate(AppMetaCompanion.insert(key: key, value: value));
}
