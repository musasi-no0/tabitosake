import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// 訪問の記録（都道府県・都市圏）。1回の訪問が1行で、1つの地域にいくつでも持てる。
/// 地図の色（段階）・「その段階になった日」は記録から計算する（docs/visit-history-design.md）。
/// area_id は版付き（例: UEA2020:13100、PREF:13）。データの版が変わっても行は消さない。
class Visits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get areaId => text()();

  /// 段階（VisitStatus.key）
  TextColumn get status => text()();

  /// 訪問日（日付だけ）。覚えていなければ null（地図の記録として地域ごとに1つまで）
  DateTimeColumn get visitedOn => dateTime().nullable()();
  TextColumn get memo => text().withDefault(const Constant(''))();

  /// 旅行。null なら地図の記録（地図の操作で足し・消す）
  TextColumn get tripId => text().nullable().references(Trips, #id)();
  DateTimeColumn get updatedAt => dateTime()();
}

/// 乗車・走行の記録（鉄道・高速道路の区間）。1回の乗車が1行で、1つの区間にいくつでも持てる。
/// 区間IDの頭（seg_・hw_）で鉄道・高速道路が分かれる。乗車済み・初乗車日は記録から計算する
class Rides extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get segId => text()();

  /// 乗車日・走行日（日付だけ）。覚えていなければ null（地図の記録として区間ごとに1つまで）
  DateTimeColumn get riddenOn => dateTime().nullable()();
  TextColumn get memo => text().withDefault(const Constant(''))();

  /// 旅行。null なら地図の記録（地図の操作で足し・消す）
  TextColumn get tripId => text().nullable().references(Trips, #id)();
  DateTimeColumn get updatedAt => dateTime()();
}

/// 地域（都道府県・都市圏）のメモ（訪問ごとのメモとは別の、地域全体のメモ）
class AreaNotes extends Table {
  TextColumn get areaId => text()();
  TextColumn get memo => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {areaId};
}

/// 旅行（旅行記）。記録は旅行のIDで結び付ける（名前は変わることがあるため）
class Trips extends Table {
  /// `trip_` ＋ UUID（バックアップ・端末の移行・将来の同期でも変わらない）
  TextColumn get id => text()();
  TextColumn get title => text()();
  DateTimeColumn get startsOn => dateTime().nullable()();
  DateTimeColumn get endsOn => dateTime().nullable()();
  TextColumn get memo => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// 取り込み済みの印など、アプリの状態
class AppMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Visits, Rides, AreaNotes, Trips, AppMeta])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'tabitosake'));

  /// 1: 最初の版（area_visits・segment_rides）、2: 訪問の履歴（visit_records）、
  /// 3: area_visits.visited_on、4: 乗車の履歴（ride_records）、
  /// 5: 正規化（visits・rides・area_notes・trips に移し、古い表は消す）
  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 5) await _normalize(m, from);
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// 版1〜4の表（地図の記録・履歴に分かれていた）を、版5の記録の表に移す。
  /// 古い表の定義はもうないので、SQL で直接読む
  Future<void> _normalize(Migrator m, int from) async {
    await m.createTable(trips);
    await m.createTable(visits);
    await m.createTable(rides);
    await m.createTable(areaNotes);
    final visitedOn = from >= 3 ? 'visited_on' : 'NULL';
    // 地図の記録: 段階は一番上のフラグ（段階は1つだけ持つ）
    await customStatement(
      '''
      INSERT INTO visits (area_id, status, visited_on, memo, trip_id, updated_at)
      SELECT area_id,
        CASE WHEN lived THEN 'lived' WHEN stayed THEN 'stayed' WHEN walked THEN 'walked'
             WHEN alighted THEN 'alighted' ELSE 'passed' END,
        $visitedOn, '', NULL, updated_at
      FROM area_visits WHERE passed OR alighted OR walked OR stayed OR lived''',
    );
    await customStatement('''
      INSERT INTO area_notes (area_id, memo, updated_at)
      SELECT area_id, memo, updated_at FROM area_visits WHERE memo <> ''
      ''');
    if (from >= 2) {
      await customStatement(
        '''
        INSERT INTO visits (area_id, status, visited_on, memo, trip_id, updated_at)
        SELECT area_id, status, visited_on, memo, NULL, updated_at FROM visit_records''',
      );
      await customStatement('DROP TABLE visit_records');
    }
    await customStatement('''
      INSERT INTO rides (seg_id, ridden_on, memo, trip_id, updated_at)
      SELECT seg_id, ridden_on, '', NULL, updated_at FROM segment_rides''');
    if (from >= 4) {
      await customStatement('''
        INSERT INTO rides (seg_id, ridden_on, memo, trip_id, updated_at)
        SELECT seg_id, ridden_on, memo, NULL, updated_at FROM ride_records''');
      await customStatement('DROP TABLE ride_records');
    }
    await customStatement('DROP TABLE area_visits');
    await customStatement('DROP TABLE segment_rides');
  }

  Future<String?> meta(String key) async => (await (select(
    appMeta,
  )..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setMeta(String key, String value) => into(appMeta)
      .insertOnConflictUpdate(AppMetaCompanion.insert(key: key, value: value));
}
