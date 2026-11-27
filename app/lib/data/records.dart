import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'areas.dart';
import 'database.dart';
import 'rail_graph.dart';
import 'visit_status.dart';

/// 都市圏1つ分の記録
@immutable
class AreaRecord {
  const AreaRecord({this.flags = const {}, this.memo = ''});

  final Set<VisitStatus> flags;
  final String memo;

  VisitStatus? get top => VisitStatus.top(flags);

  AreaRecord copyWith({Set<VisitStatus>? flags, String? memo}) =>
      AreaRecord(flags: flags ?? this.flags, memo: memo ?? this.memo);
}

/// 個人の記録（都市圏の踏破フラグ・メモと、鉄道の乗車区間）。
///
/// 端末内 DB に保存し、画面にはメモリ上の写しを見せる。変更はすぐ DB に書き込み、
/// 直前の変更は [undo] で取り消せる（S-3-3）。
class RecordsStore extends ChangeNotifier {
  RecordsStore(this._db);

  /// 乗車記録の引き継ぎを済ませた区間データの版
  static const _railVersionKey = 'rail_migrated_version';

  final AppDatabase _db;
  final Map<String, AreaRecord> _areas = {};
  final Set<String> _ridden = {};

  /// 取り消し用: 直前の変更を元に戻す処理
  Future<void> Function()? _undo;

  AreaRecord area(String areaId) => _areas[areaId] ?? const AreaRecord();
  Set<String> get riddenSegments => Set.unmodifiable(_ridden);
  bool get canUndo => _undo != null;
  bool isRidden(String segId) => _ridden.contains(segId);

  /// 一番上の段階ごとの area_id 一覧（地図の色分け用）
  Map<VisitStatus, List<String>> areasByTopStatus() {
    final out = {for (final s in VisitStatus.values) s: <String>[]};
    _areas.forEach((id, r) {
      final top = r.top;
      if (top != null) out[top]!.add(id);
    });
    return out;
  }

  /// DB から読み込む
  Future<void> load() async {
    _areas
      ..clear()
      ..addEntries(
        (await _db.select(_db.areaVisits).get()).map(
          (r) => MapEntry(
            r.areaId,
            AreaRecord(
              flags: {
                if (r.passed) VisitStatus.passed,
                if (r.alighted) VisitStatus.alighted,
                if (r.walked) VisitStatus.walked,
                if (r.stayed) VisitStatus.stayed,
                if (r.lived) VisitStatus.lived,
              },
              memo: r.memo,
            ),
          ),
        ),
      );
    _ridden
      ..clear()
      ..addAll((await _db.select(_db.segmentRides).get()).map((r) => r.segId));
    notifyListeners();
  }

  // ------------------------------------------------------------ バックアップ（S-6-1）

  static const backupFormat = 'tabitosake-backup';

  /// PoC（geometric-history）のバックアップの形式名。PoC から記録を移すために読み込める
  static const legacyBackupFormat = 'geometric-history-backup';

  /// 読み込めるバックアップの大きさと件数の上限（2026-11-27 決定。今の記録は都市圏約200件・区間約4,500件）
  static const maxBackupBytes = 10 * 1024 * 1024;
  static const maxBackupEntries = 50000;

  /// メモの長さの上限（文字数）。異常に大きなファイルで DB や画面が重くならないようにする
  static const maxMemoLength = 10000;

  /// すべての記録を JSON にする。[data] は書き出したときのデータの版で、読み込むときに
  /// 区間ID・都市圏IDを確かめるのに使う
  Future<String> exportJson(DataVersions data) async {
    final areas = await _db.select(_db.areaVisits).get();
    final rides = await _db.select(_db.segmentRides).get();
    return const JsonEncoder.withIndent(' ').convert({
      'format': backupFormat,
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'data': {'rail': data.rail, 'areas': data.areas},
      'areas': [
        for (final r in areas)
          {
            'area_id': r.areaId,
            for (final s in VisitStatus.values) s.key: _flag(r, s),
            'memo': r.memo,
            'updated_at': r.updatedAt.toIso8601String(),
          },
      ],
      'rides': [
        for (final r in rides)
          {
            'seg_id': r.segId,
            'ridden_on': r.riddenOn?.toIso8601String(),
            'updated_at': r.updatedAt.toIso8601String(),
          },
      ],
    });
  }

  /// バックアップの JSON で、すべての記録を置き換える。
  ///
  /// 中身はすべて確かめてから書き込む（途中で失敗したら、今の記録は変えない）。
  /// 形式が誤っていれば [FormatException]。今のデータにない ID は次のように扱う:
  /// - 書き出したときの版が分かっていて（[BackupCheck]）、その版にあったなら今のデータか
  ///   引き継ぎ表にあるはずの ID → 壊れているとみなし、取り込まずに件数を返す
  /// - 版が分からない（新しいアプリで書き出した、版の記録がない古いバックアップ）→ 形式が正しければ残す
  Future<ImportResult> importJson(String json, BackupCheck check) async {
    if (json.length > maxBackupBytes) {
      throw const FormatException('ファイルが大きすぎます');
    }
    final j = jsonDecode(json);
    if (j is! Map<String, dynamic> ||
        (j['format'] != backupFormat && j['format'] != legacyBackupFormat)) {
      throw const FormatException('このアプリのバックアップファイルではありません');
    }
    final version = j['version'];
    if (version is! int) throw const FormatException('ファイルの版が読めません');
    if (version > 1) {
      throw const FormatException('新しい版のアプリで作られたバックアップです');
    }
    final data = j['data'] is Map ? j['data'] as Map : const {};
    final railVersion = data['rail'] is String ? data['rail'] as String : null;

    final now = DateTime.now();
    final areas = <AreaVisitsCompanion>[];
    final rides = <SegmentRidesCompanion>[];
    var brokenAreas = 0, brokenRides = 0;
    final seen = <String>{};

    for (final e in _entries(j, 'areas')) {
      final id = _id(e, 'area_id', _areaIdPattern, seen);
      if (!check.isKnownArea(id)) {
        brokenAreas++;
        continue;
      }
      bool flag(String key) => switch (e[key]) {
        null => false,
        final bool b => b,
        _ => throw FormatException('都市圏 $id の $key が真偽値ではありません'),
      };
      final memo = e['memo'] ?? '';
      if (memo is! String || memo.length > maxMemoLength) {
        throw FormatException('都市圏 $id のメモが読めません');
      }
      areas.add(
        AreaVisitsCompanion.insert(
          areaId: id,
          passed: Value(flag('passed')),
          alighted: Value(flag('alighted')),
          walked: Value(flag('walked')),
          stayed: Value(flag('stayed')),
          lived: Value(flag('lived')),
          memo: Value(memo),
          updatedAt: _date(e, 'updated_at') ?? now,
        ),
      );
    }
    for (final e in _entries(j, 'rides')) {
      final id = _id(e, 'seg_id', _segIdPattern, seen);
      if (!check.isKnownSegment(id, railVersion)) {
        brokenRides++;
        continue;
      }
      rides.add(
        SegmentRidesCompanion.insert(
          segId: id,
          riddenOn: Value(_date(e, 'ridden_on')),
          updatedAt: _date(e, 'updated_at') ?? now,
        ),
      );
    }

    await _db.transaction(() async {
      await _db.delete(_db.areaVisits).go();
      await _db.delete(_db.segmentRides).go();
      await _db.batch((b) {
        b.insertAll(_db.areaVisits, areas);
        b.insertAll(_db.segmentRides, rides);
      });
    });
    _undo = null;
    await load();
    return ImportResult(
      areas: areas.length,
      rides: rides.length,
      brokenAreas: brokenAreas,
      brokenRides: brokenRides,
    );
  }

  /// 都市圏ID（例: UEA2020:13100）と区間ID（例: seg_0015320f6607）の形式
  static final _areaIdPattern = RegExp(
    r'^[A-Za-z0-9]{1,16}:[A-Za-z0-9]{1,16}$',
  );
  static final _segIdPattern = RegExp(r'^seg_[0-9a-f]{12}$');

  static Iterable<Map<String, dynamic>> _entries(
    Map<String, dynamic> j,
    String key,
  ) {
    final list = j[key] ?? const [];
    if (list is! List) throw FormatException('$key が一覧ではありません');
    if (list.length > maxBackupEntries) {
      throw FormatException('$key の件数が多すぎます（${list.length} 件）');
    }
    return list.map(
      (e) => e is Map<String, dynamic>
          ? e
          : throw FormatException('$key に読めない記録があります'),
    );
  }

  /// ID を取り出して形式と重複を確かめる（都市圏と区間は形式が違うので、seen は共用でよい）
  static String _id(
    Map<String, dynamic> e,
    String key,
    RegExp pattern,
    Set<String> seen,
  ) {
    final id = e[key];
    if (id is! String || !pattern.hasMatch(id)) {
      throw FormatException('$key の形式が正しくありません');
    }
    if (!seen.add(id)) throw FormatException('$id が2回出てきます');
    return id;
  }

  static DateTime? _date(Map<String, dynamic> e, String key) {
    final v = e[key];
    if (v == null) return null;
    final d = v is String ? DateTime.tryParse(v) : null;
    if (d == null) throw FormatException('$key の日時が読めません');
    return d;
  }

  static bool _flag(AreaVisit r, VisitStatus s) => switch (s) {
    VisitStatus.passed => r.passed,
    VisitStatus.alighted => r.alighted,
    VisitStatus.walked => r.walked,
    VisitStatus.stayed => r.stayed,
    VisitStatus.lived => r.lived,
  };

  /// フラグを切り替える
  Future<void> toggleFlag(String areaId, VisitStatus s) {
    final cur = area(areaId);
    final flags = {...cur.flags};
    flags.contains(s) ? flags.remove(s) : flags.add(s);
    return _save(areaId, cur.copyWith(flags: flags));
  }

  Future<void> setMemo(String areaId, String memo) =>
      _save(areaId, area(areaId).copyWith(memo: memo.trim()));

  /// 直前の変更を取り消す
  Future<void> undo() async {
    final action = _undo;
    if (action == null) return;
    _undo = null;
    await action();
    _undo = null;
    notifyListeners();
  }

  /// データの作り直しで区間IDが変わったとき、古いIDの乗車記録を今の区間に移す。
  /// 今の区間は、乗車済みの古い区間との重なりが長さの半分以上あれば乗車済みにする。
  ///
  /// 古いIDの記録は消さずに残す（表示や集計には使われない）。同じ区間が後の版で戻ってきたとき、
  /// そのまま記録が戻るようにするため。引き継ぎは区間データの版ごとに1回だけ行う
  /// （そうしないと、引き継いだ区間を未乗に戻しても次の起動で乗車済みに戻ってしまう）。
  /// [force] はバックアップを読み込んだ直後に使う。乗車済みにした区間の数を返す。
  Future<int> migrateRetired(RailGraph graph, {bool force = false}) async {
    if (!force && await _db.meta(_railVersionKey) == graph.version) return 0;
    final cover = <String, double>{};
    for (final id in _ridden) {
      if (graph.segments.containsKey(id)) continue;
      for (final (next, m) in graph.retired[id] ?? const <(String, double)>[]) {
        cover[next] = (cover[next] ?? 0) + m;
      }
    }
    final added = [
      for (final MapEntry(key: id, value: m) in cover.entries)
        if (!_ridden.contains(id) && m >= graph.segments[id]!.km * 1000 * 0.5)
          id,
    ];
    final now = DateTime.now();
    await _db.transaction(() async {
      await _db.batch(
        (b) => b.insertAll(_db.segmentRides, [
          for (final id in added)
            SegmentRidesCompanion.insert(segId: id, updatedAt: now),
        ], mode: InsertMode.insertOrReplace),
      );
      await _db.setMeta(_railVersionKey, graph.version);
    });
    if (added.isNotEmpty) {
      _ridden.addAll(added);
      _undo = null;
      notifyListeners();
    }
    return added.length;
  }

  /// 区間をまとめて乗車済み／未乗にする
  Future<void> setRidden(Iterable<String> segIds, bool ridden) async {
    final changed = segIds
        .where((id) => _ridden.contains(id) != ridden)
        .toList();
    if (changed.isEmpty) return;
    _undo = () => setRidden(changed, !ridden);
    ridden ? _ridden.addAll(changed) : _ridden.removeAll(changed);
    notifyListeners();
    final now = DateTime.now();
    await _db.transaction(() async {
      if (ridden) {
        await _db.batch(
          (b) => b.insertAll(_db.segmentRides, [
            for (final id in changed)
              SegmentRidesCompanion.insert(segId: id, updatedAt: now),
          ], mode: InsertMode.insertOrReplace),
        );
      } else {
        await (_db.delete(
          _db.segmentRides,
        )..where((t) => t.segId.isIn(changed))).go();
      }
    });
  }

  Future<void> _save(String areaId, AreaRecord next) async {
    final before = area(areaId);
    _undo = () => _save(areaId, before);
    _areas[areaId] = next;
    notifyListeners();
    await _db
        .into(_db.areaVisits)
        .insertOnConflictUpdate(
          AreaVisitsCompanion.insert(
            areaId: areaId,
            passed: Value(next.flags.contains(VisitStatus.passed)),
            alighted: Value(next.flags.contains(VisitStatus.alighted)),
            walked: Value(next.flags.contains(VisitStatus.walked)),
            stayed: Value(next.flags.contains(VisitStatus.stayed)),
            lived: Value(next.flags.contains(VisitStatus.lived)),
            memo: Value(next.memo),
            updatedAt: DateTime.now(),
          ),
        );
  }
}

/// 記録を書き出したときのデータの版
@immutable
class DataVersions {
  const DataVersions({required this.rail, required this.areas});

  DataVersions.of(RailGraph graph, AreaIndex index)
    : this(rail: graph.version, areas: index.version);

  final String rail;
  final String areas;
}

/// バックアップを読み込むときに、ID が今のデータで使えるかを確かめる
class BackupCheck {
  BackupCheck({
    required this.railVersions,
    required this.segmentExists,
    required this.areaVersion,
    required this.areaExists,
  });

  BackupCheck.of(RailGraph graph, AreaIndex index)
    : this(
        railVersions: graph.versions,
        segmentExists: (id) =>
            graph.segments.containsKey(id) || graph.retired.containsKey(id),
        areaVersion: index.version,
        areaExists: index.byId.containsKey,
      );

  /// これまでの区間データの版
  final Set<String> railVersions;

  /// 今の区間か、引き継ぎ表にある古い区間なら true
  final bool Function(String segId) segmentExists;

  /// 今の都市圏データの版（area_id の頭に付く）
  final String areaVersion;
  final bool Function(String areaId) areaExists;

  /// 区間IDを取り込んでよいか。書き出したときの版 [backupVersion] が履歴にあるのに、
  /// 今の区間にも引き継ぎ表にもない ID は壊れている。版が分からなければ残す
  bool isKnownSegment(String segId, String? backupVersion) =>
      segmentExists(segId) || !railVersions.contains(backupVersion);

  /// 都市圏IDを取り込んでよいか。都市圏IDには版が付いているので（UEA2020:13100）、
  /// 今の版なのに一覧にない ID は壊れている。ほかの版の ID は残す
  bool isKnownArea(String areaId) =>
      areaExists(areaId) || !areaId.startsWith('$areaVersion:');
}

/// バックアップの読み込み結果（取り込んだ件数と、壊れていて除いた件数）
@immutable
class ImportResult {
  const ImportResult({
    required this.areas,
    required this.rides,
    required this.brokenAreas,
    required this.brokenRides,
  });

  final int areas;
  final int rides;
  final int brokenAreas;
  final int brokenRides;
}
