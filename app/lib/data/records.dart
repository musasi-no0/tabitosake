import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'areas.dart';
import 'database.dart';
import 'expressway_graph.dart';
import 'line_graph.dart';
import 'rail_graph.dart';
import 'visit_status.dart';

/// 都市圏1つ分の記録
@immutable
class AreaRecord {
  const AreaRecord({this.flags = const {}, this.memo = '', this.date});

  final Set<VisitStatus> flags;
  final String memo;

  /// 地図で付けた記録の訪問日（分からなければ null）
  final DateTime? date;

  VisitStatus? get top => VisitStatus.top(flags);

  static const _keep = Object();

  /// [date] に null を渡すと訪問日を消す（渡さなければそのまま）
  AreaRecord copyWith({
    Set<VisitStatus>? flags,
    String? memo,
    Object? date = _keep,
  }) => AreaRecord(
    flags: flags ?? this.flags,
    memo: memo ?? this.memo,
    date: identical(date, _keep) ? this.date : date as DateTime?,
  );
}

/// 訪問の履歴1件（S-3-4）。日付は覚えていなければ null
@immutable
class VisitEntry {
  const VisitEntry({
    required this.id,
    required this.areaId,
    required this.status,
    this.date,
    this.memo = '',
  });

  final int id;
  final String areaId;
  final VisitStatus status;
  final DateTime? date;
  final String memo;

  /// 新しい順（日付のない記録は最後、同じなら後から足した順）
  static int newestFirst(VisitEntry a, VisitEntry b) {
    final (da, db) = (a.date, b.date);
    if (da == null || db == null) {
      if (da != db) return da == null ? 1 : -1;
    } else if (da != db) {
      return db.compareTo(da);
    }
    return b.id.compareTo(a.id);
  }
}

/// 地域の段階の下限（手で下げられない段階）と、その元になった記録
@immutable
class StatusFloor {
  const StatusFloor(this.status, this.visits, this.childAreas);

  /// 下限の段階（下限がなければ null）
  final VisitStatus? status;

  /// 下限の元になった履歴（下限と同じ段階のもの）
  final List<VisitEntry> visits;

  /// 下限の元になった都市圏（都道府県の下限のとき。中心都市がその都道府県にある都市圏）
  final List<String> childAreas;
}

/// 個人の記録（都市圏の踏破フラグ・メモと、鉄道の乗車区間・高速道路の走行区間）。
///
/// 鉄道と高速道路の区間は同じ表（segment_rides）に持つ。区間IDの頭（seg_・hw_）で分かれるので混ざらない。
///
/// 端末内 DB に保存し、画面にはメモリ上の写しを見せる。変更はすぐ DB に書き込み、
/// 直前の変更は [undo] で取り消せる（S-3-3）。
class RecordsStore extends ChangeNotifier {
  RecordsStore(this._db);

  /// 記録の引き継ぎを済ませた区間データの版（ネットワークごと。鉄道は rail_migrated_version）
  static String _migratedKey(Network n) => '${n.name}_migrated_version';

  final AppDatabase _db;

  /// 手早い記録（地図で段階を選ぶだけの記録）とメモ
  final Map<String, AreaRecord> _areas = {};

  /// 訪問の履歴（id → 記録）
  final Map<int, VisitEntry> _visits = {};

  /// 都道府県 → 中心都市がその都道府県にある都市圏（[setAreaParents] で渡す）
  Map<String, List<String>> _childAreas = const {};

  /// 地図の色に使う段階（手早い記録・履歴・都市圏から来る段階のうち一番上）。記録が変わるたびに作り直す
  Map<String, VisitStatus> _status = const {};
  final Set<String> _ridden = {};

  /// 乗車日（乗車済みの区間のうち、日付がわかっているものだけ。日付だけを持つ）
  final Map<String, DateTime> _rideDates = {};

  /// 取り消し用: 直前の変更を元に戻す処理
  Future<void> Function()? _undo;

  /// 手早い記録とメモ（地図の色は [status]）
  AreaRecord area(String areaId) => _areas[areaId] ?? const AreaRecord();

  /// 地域の段階（地図の色）。手早い記録・履歴・都市圏から来る段階のうち一番上。未踏なら null
  VisitStatus? status(String areaId) => _status[areaId];

  /// 地域の訪問の履歴（新しい順）
  List<VisitEntry> visitsOf(String areaId) =>
      _visits.values.where((v) => v.areaId == areaId).toList()
        ..sort(VisitEntry.newestFirst);

  /// 都市圏 → 中心都市の都道府県の対応を渡す。都道府県の段階は、中心都市がその都道府県にある
  /// 都市圏の段階より下にならない（docs/visit-history-design.md）
  void setAreaParents(Map<String, String> parentOf) {
    final children = <String, List<String>>{};
    parentOf.forEach(
      (area, pref) => children.putIfAbsent(pref, () => []).add(area),
    );
    _childAreas = children;
    _recompute();
    notifyListeners();
  }

  /// 手で下げられない段階と、その元になった記録（履歴と、都道府県なら都市圏）
  StatusFloor floorOf(String areaId) {
    final visits = visitsOf(areaId);
    final children = [
      for (final c in _childAreas[areaId] ?? const <String>[])
        if (_status[c] != null) c,
    ];
    final levels = [
      ...visits.map((v) => v.status),
      ...children.map((c) => _status[c]!),
    ];
    final top = VisitStatus.top(levels.toSet());
    if (top == null) return const StatusFloor(null, [], []);
    return StatusFloor(
      top,
      [
        for (final v in visits)
          if (v.status == top) v,
      ],
      [
        for (final c in children)
          if (_status[c] == top) c,
      ],
    );
  }

  /// 段階を計算し直す（都市圏を先に、都道府県はそのあと都市圏の段階も含めて）
  void _recompute() {
    final levels = <String, Set<VisitStatus>>{};
    void add(String id, VisitStatus? s) {
      if (s != null) levels.putIfAbsent(id, () => {}).add(s);
    }

    _areas.forEach((id, r) => add(id, r.top));
    for (final v in _visits.values) {
      add(v.areaId, v.status);
    }
    final out = <String, VisitStatus>{
      for (final MapEntry(key: id, value: ls) in levels.entries)
        id: VisitStatus.top(ls)!,
    };
    _childAreas.forEach((pref, children) {
      final ls = {?out[pref], for (final c in children) ?out[c]};
      if (VisitStatus.top(ls) case final s?) out[pref] = s;
    });
    _status = out;
  }

  Set<String> get riddenSegments => Set.unmodifiable(_ridden);
  bool get canUndo => _undo != null;

  /// 「元に戻す」を出さなくする（画面を開き直したときなど、前の操作を取り消させない）
  void forgetUndo() {
    if (_undo == null) return;
    _undo = null;
    notifyListeners();
  }

  bool isRidden(String segId) => _ridden.contains(segId);

  /// 区間の乗車日（乗車済みでないか、日付がわからなければ null）
  DateTime? rideDate(String segId) => _rideDates[segId];

  /// 段階（[status]）ごとの area_id 一覧（地図の色分け用）
  Map<VisitStatus, List<String>> areasByTopStatus() {
    final out = {for (final s in VisitStatus.values) s: <String>[]};
    _status.forEach((id, s) => out[s]!.add(id));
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
              date: r.visitedOn == null ? null : _dateOnly(r.visitedOn!),
            ),
          ),
        ),
      );
    _visits
      ..clear()
      ..addAll({
        for (final r in await _db.select(_db.visitRecords).get())
          if (VisitStatus.fromKey(r.status) case final s?)
            r.id: VisitEntry(
              id: r.id,
              areaId: r.areaId,
              status: s,
              date: r.visitedOn == null ? null : _dateOnly(r.visitedOn!),
              memo: r.memo,
            ),
      });
    final rides = await _db.select(_db.segmentRides).get();
    _ridden
      ..clear()
      ..addAll(rides.map((r) => r.segId));
    _rideDates
      ..clear()
      ..addAll({
        for (final r in rides)
          if (r.riddenOn case final d?) r.segId: _dateOnly(d),
      });
    // 段階は1つだけ持つ（2026-12-05 決定）。それ以前の記録や古いバックアップで複数の段階が
    // 付いているものは、一番上だけを残す（地図の色・統計は前から一番上で数えているので変わらない）
    final multi = {
      for (final MapEntry(key: id, value: r) in _areas.entries)
        if (r.flags.length > 1) id: r.copyWith(flags: {r.top!}),
    };
    if (multi.isNotEmpty) {
      _areas.addAll(multi);
      await _write(multi);
    }
    _recompute();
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
    final visits = await _db.select(_db.visitRecords).get();
    return const JsonEncoder.withIndent(' ').convert({
      'format': backupFormat,
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'data': {
        'rail': data.rail,
        'expressway': data.expressway,
        'areas': data.areas,
      },
      'areas': [
        for (final r in areas)
          {
            'area_id': r.areaId,
            for (final s in VisitStatus.values) s.key: _flag(r, s),
            'memo': r.memo,
            'visited_on': r.visitedOn?.toIso8601String(),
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
      // 訪問の履歴（S-3-4）。この項目がない古いバックアップは、履歴なしとして読む
      'visits': [
        for (final v in visits)
          {
            'area_id': v.areaId,
            'status': v.status,
            'visited_on': v.visitedOn?.toIso8601String(),
            'memo': v.memo,
            'updated_at': v.updatedAt.toIso8601String(),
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
    String? dataVersion(String key) =>
        data[key] is String ? data[key] as String : null;
    final backupVersions = {
      for (final n in Network.values) n: dataVersion(n.name),
    };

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
          visitedOn: Value(_date(e, 'visited_on')),
          updatedAt: _date(e, 'updated_at') ?? now,
        ),
      );
    }
    for (final e in _entries(j, 'rides')) {
      final id = _id(e, 'seg_id', _segIdPattern, seen);
      if (!check.isKnownSegment(id, backupVersions)) {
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

    final visits = <VisitRecordsCompanion>[];
    for (final e in _entries(j, 'visits')) {
      final id = e['area_id'];
      if (id is! String || !_areaIdPattern.hasMatch(id)) {
        throw const FormatException('訪問の履歴の area_id の形式が正しくありません');
      }
      if (!check.isKnownArea(id)) {
        brokenAreas++;
        continue;
      }
      final status = e['status'];
      if (status is! String || VisitStatus.fromKey(status) == null) {
        throw FormatException('訪問の履歴（$id）の段階が読めません');
      }
      final memo = e['memo'] ?? '';
      if (memo is! String || memo.length > maxMemoLength) {
        throw FormatException('訪問の履歴（$id）のメモが読めません');
      }
      visits.add(
        VisitRecordsCompanion.insert(
          areaId: id,
          status: status,
          visitedOn: Value(_date(e, 'visited_on')),
          memo: Value(memo),
          updatedAt: _date(e, 'updated_at') ?? now,
        ),
      );
    }

    await _db.transaction(() async {
      await _db.delete(_db.areaVisits).go();
      await _db.delete(_db.segmentRides).go();
      await _db.delete(_db.visitRecords).go();
      await _db.batch((b) {
        b.insertAll(_db.areaVisits, areas);
        b.insertAll(_db.segmentRides, rides);
        b.insertAll(_db.visitRecords, visits);
      });
    });
    _undo = null;
    await load();
    return ImportResult(
      areas: areas.length,
      rides: rides.length,
      visits: visits.length,
      brokenAreas: brokenAreas,
      brokenRides: brokenRides,
    );
  }

  /// 都市圏ID（例: UEA2020:13100）と区間ID（鉄道 seg_0015320f6607、高速道路 hw_000883e5a442）の形式
  static final _areaIdPattern = RegExp(
    r'^[A-Za-z0-9]{1,16}:[A-Za-z0-9]{1,16}$',
  );
  static final _segIdPattern = RegExp(r'^(seg|hw)_[0-9a-f]{12}$');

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

  /// 段階を [s] にする（null なら未踏）。段階は1つだけ持つので、ほかの段階は外れる。
  /// [date] を渡すと訪問日も付ける。詳しくは [setStatusMany]
  Future<void> setStatus(String areaId, VisitStatus? s, {DateTime? date}) =>
      setStatusMany([areaId], s, date: date);

  /// 地図の記録の訪問日を、より前の日付（または空のところに日付）に書き直す。
  /// 前の訪問日があれば、その記録（段階と訪問日）を訪問の履歴に移す（同じ段階が2回あった場合、
  /// 例えば2回住んだ場合に、前の日付も実際の出来事として残すため）。記録がない地域は変えない
  Future<void> rewriteVisitDate(String areaId, DateTime date) => runAsOne([
    () async {
      final r = area(areaId);
      if (r.top != null && r.date != null) {
        await addVisit(areaId, r.top!, date: r.date);
      }
    },
    () => setVisitDate(areaId, date),
  ]);

  /// いくつかの操作を続けて行い、元に戻すときはまとめて（逆の順に）戻す
  Future<void> runAsOne(List<Future<void> Function()> actions) async {
    final undos = <Future<void> Function()>[];
    for (final action in actions) {
      _undo = null;
      await action();
      if (_undo case final u?) undos.add(u);
    }
    _undo = undos.isEmpty
        ? null
        : () async {
            for (final u in undos.reversed) {
              await u();
            }
          };
    notifyListeners();
  }

  /// 地図で付けた記録の訪問日を変える（null なら消す）。記録がない（未踏）地域は変えない
  Future<void> setVisitDate(String areaId, DateTime? date) async {
    final r = area(areaId);
    if (r.top == null) return;
    final d = date == null ? null : _dateOnly(date);
    if (r.date == d) return;
    await _save(areaId, r.copyWith(date: d));
  }

  /// [areaIds] のすべてで段階を [s] にする（null なら未踏）。メモは変えない。
  /// まとめて1回の操作として元に戻せる。記録が変わった数を返す
  ///
  /// 地図の記録の訪問日は「その段階になった日」。訪問日の付いた記録を上の段階に上げるときは、
  /// 前の記録（段階と訪問日）を訪問の履歴に移し、訪問日は [date]（渡さなければなし）にする。
  /// 下げるとき（直すとき）は書き換えるだけで、訪問日は残す（[date] を渡せばそれにする）。
  /// 未踏にすると訪問日も消える。履歴に移した分も含めて、まとめて元に戻せる
  Future<int> setStatusMany(
    Iterable<String> areaIds,
    VisitStatus? s, {
    DateTime? date,
  }) async {
    final flags = {?s};
    final d = date == null ? null : _dateOnly(date);
    final next = <String, AreaRecord>{};
    final moved = <VisitEntry>[];
    for (final id in areaIds) {
      final old = area(id);
      if (setEquals(old.flags, flags)) continue;
      final raised = s != null && old.top != null && s.index > old.top!.index;
      if (raised && old.date != null) {
        moved.add(
          VisitEntry(id: 0, areaId: id, status: old.top!, date: old.date),
        );
      }
      next[id] = old.copyWith(
        flags: flags,
        date: s == null ? null : (raised ? d : d ?? old.date),
      );
    }
    if (moved.isEmpty) {
      await _saveAll(next);
      return next.length;
    }
    // 前の記録を履歴に移す。元に戻すと、地図の記録も移した履歴もまとめて戻る
    final before = {for (final id in next.keys) id: area(id)};
    final added = <int>[];
    for (final v in moved) {
      added.add((await addVisit(v.areaId, v.status, date: v.date)).id);
    }
    await _saveAll(next);
    _undo = () async {
      await _saveAll(before);
      await _putVisits({for (final id in added) id: null});
    };
    return next.length;
  }

  Future<void> setMemo(String areaId, String memo) =>
      _save(areaId, area(areaId).copyWith(memo: memo.trim()));

  // ------------------------------------------------------------ 訪問の履歴（S-3-4）

  /// 訪問の履歴を足す。元に戻すと消える
  Future<VisitEntry> addVisit(
    String areaId,
    VisitStatus status, {
    DateTime? date,
    String memo = '',
  }) async {
    final d = date == null ? null : _dateOnly(date);
    final id = await _db
        .into(_db.visitRecords)
        .insert(
          VisitRecordsCompanion.insert(
            areaId: areaId,
            status: status.key,
            visitedOn: Value(d),
            memo: Value(memo.trim()),
            updatedAt: DateTime.now(),
          ),
        );
    final e = VisitEntry(
      id: id,
      areaId: areaId,
      status: status,
      date: d,
      memo: memo.trim(),
    );
    _visits[id] = e;
    _undo = () => _putVisits({id: null});
    _recompute();
    notifyListeners();
    return e;
  }

  /// 訪問の履歴を書き換える（id で引く）
  Future<void> updateVisit(VisitEntry e) => _putVisits({
    e.id: VisitEntry(
      id: e.id,
      areaId: e.areaId,
      status: e.status,
      date: e.date == null ? null : _dateOnly(e.date!),
      memo: e.memo.trim(),
    ),
  });

  /// 訪問の履歴を消す
  Future<void> deleteVisit(int id) => _putVisits({id: null});

  /// 訪問の履歴をまとめて書き換える（null なら消す）。元に戻すと、まとめて前の状態に戻る
  Future<void> _putVisits(Map<int, VisitEntry?> next) async {
    if (next.isEmpty) return;
    final before = {for (final id in next.keys) id: _visits[id]};
    _undo = () => _putVisits(before);
    next.forEach((id, e) => e == null ? _visits.remove(id) : _visits[id] = e);
    _recompute();
    notifyListeners();
    final now = DateTime.now();
    await _db.transaction(() async {
      for (final MapEntry(key: id, value: e) in next.entries) {
        if (e == null) {
          await (_db.delete(
            _db.visitRecords,
          )..where((t) => t.id.equals(id))).go();
        } else {
          await _db
              .into(_db.visitRecords)
              .insertOnConflictUpdate(
                VisitRecordsCompanion.insert(
                  id: Value(id),
                  areaId: e.areaId,
                  status: e.status.key,
                  visitedOn: Value(e.date),
                  memo: Value(e.memo),
                  updatedAt: now,
                ),
              );
        }
      }
    });
  }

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
  Future<int> migrateRetired(LineGraph graph, {bool force = false}) async {
    final key = _migratedKey(graph.network);
    if (!force && await _db.meta(key) == graph.version) return 0;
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
      await _db.setMeta(key, graph.version);
    });
    if (added.isNotEmpty) {
      _ridden.addAll(added);
      _undo = null;
      notifyListeners();
    }
    return added.length;
  }

  /// 区間をまとめて乗車済み／未乗にする
  /// 区間を乗車済みにする（[ridden] が false なら未乗に戻す）。
  /// 乗車済みにするとき [on] を渡すと乗車日も付ける。すでに乗車済みでも乗車日がない区間には
  /// 付けるが、乗車日がある区間は上書きしない（前に乗った日を消さないため）
  Future<void> setRidden(
    Iterable<String> segIds,
    bool ridden, {
    DateTime? on,
  }) async {
    final ids = segIds.toSet();
    final date = on == null ? null : _dateOnly(on);
    final next = <String, (bool, DateTime?)>{
      for (final id in ids)
        if (ridden)
          if (!_ridden.contains(id))
            id: (true, date)
          else if (date != null && !_rideDates.containsKey(id))
            id: (true, date),
      if (!ridden)
        for (final id in ids)
          if (_ridden.contains(id)) id: (false, null),
    };
    await _applyRides(next);
  }

  /// 乗車済みの区間の乗車日を変える（null なら消す）。乗車済みでない区間は変えない
  Future<void> setRideDate(Iterable<String> segIds, DateTime? date) async {
    final d = date == null ? null : _dateOnly(date);
    await _applyRides({
      for (final id in segIds)
        if (_ridden.contains(id) && _rideDates[id] != d) id: (true, d),
    });
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// 乗車記録（乗車済みか・乗車日）をまとめて変える。元に戻すと、まとめて前の状態に戻る
  Future<void> _applyRides(Map<String, (bool, DateTime?)> next) async {
    if (next.isEmpty) return;
    final before = {
      for (final id in next.keys) id: (_ridden.contains(id), _rideDates[id]),
    };
    _undo = () => _applyRides(before);
    for (final MapEntry(key: id, value: (ridden, date)) in next.entries) {
      if (ridden) {
        _ridden.add(id);
      } else {
        _ridden.remove(id);
      }
      if (ridden && date != null) {
        _rideDates[id] = date;
      } else {
        _rideDates.remove(id);
      }
    }
    notifyListeners();
    final now = DateTime.now();
    final add = [
      for (final MapEntry(key: id, value: (ridden, date)) in next.entries)
        if (ridden)
          SegmentRidesCompanion.insert(
            segId: id,
            riddenOn: Value(date),
            updatedAt: now,
          ),
    ];
    final remove = [
      for (final MapEntry(key: id, value: (ridden, _)) in next.entries)
        if (!ridden) id,
    ];
    await _db.transaction(() async {
      if (add.isNotEmpty) {
        await _db.batch(
          (b) => b.insertAll(
            _db.segmentRides,
            add,
            mode: InsertMode.insertOrReplace,
          ),
        );
      }
      if (remove.isNotEmpty) {
        await (_db.delete(
          _db.segmentRides,
        )..where((t) => t.segId.isIn(remove))).go();
      }
    });
  }

  Future<void> _save(String areaId, AreaRecord next) =>
      _saveAll({areaId: next});

  /// 記録をまとめて保存する。元に戻すと、まとめて前の記録に戻る
  Future<void> _saveAll(Map<String, AreaRecord> next) async {
    if (next.isEmpty) return;
    final before = {for (final id in next.keys) id: area(id)};
    _undo = () => _saveAll(before);
    _areas.addAll(next);
    _recompute();
    notifyListeners();
    await _write(next);
  }

  /// 記録を DB に書く
  Future<void> _write(Map<String, AreaRecord> next) async {
    final now = DateTime.now();
    await _db.batch(
      (b) => b.insertAllOnConflictUpdate(_db.areaVisits, [
        for (final MapEntry(key: id, value: r) in next.entries)
          AreaVisitsCompanion.insert(
            areaId: id,
            passed: Value(r.flags.contains(VisitStatus.passed)),
            alighted: Value(r.flags.contains(VisitStatus.alighted)),
            walked: Value(r.flags.contains(VisitStatus.walked)),
            stayed: Value(r.flags.contains(VisitStatus.stayed)),
            lived: Value(r.flags.contains(VisitStatus.lived)),
            memo: Value(r.memo),
            visitedOn: Value(r.date),
            updatedAt: now,
          ),
      ]),
    );
  }
}

/// 記録を書き出したときのデータの版
@immutable
class DataVersions {
  const DataVersions({
    required this.rail,
    required this.expressway,
    required this.areas,
  });

  DataVersions.of(RailGraph rail, ExpresswayGraph expressway, AreaIndex index)
    : this(
        rail: rail.version,
        expressway: expressway.version,
        areas: index.version,
      );

  final String rail;
  final String expressway;
  final String areas;
}

/// 区間データ1つ分（鉄道・高速道路）の、バックアップの区間IDの確かめ方
class SegmentCheck {
  const SegmentCheck({required this.versions, required this.exists});

  SegmentCheck.of(LineGraph graph)
    : this(
        versions: graph.versions,
        exists: (id) =>
            graph.segments.containsKey(id) || graph.retired.containsKey(id),
      );

  /// これまでの区間データの版
  final Set<String> versions;

  /// 今の区間か、引き継ぎ表にある古い区間なら true
  final bool Function(String segId) exists;
}

/// バックアップを読み込むときに、ID が今のデータで使えるかを確かめる
class BackupCheck {
  BackupCheck({
    required this.segments,
    required this.areaVersion,
    required this.areaExists,
  });

  BackupCheck.of(RailGraph rail, ExpresswayGraph expressway, AreaIndex index)
    : this(
        segments: {
          Network.rail: SegmentCheck.of(rail),
          Network.expressway: SegmentCheck.of(expressway),
        },
        areaVersion: index.version,
        areaExists: index.byId.containsKey,
      );

  /// ネットワークごとの区間IDの確かめ方
  final Map<Network, SegmentCheck> segments;

  /// 今の都市圏データの版（area_id の頭に付く）
  final String areaVersion;
  final bool Function(String areaId) areaExists;

  /// 区間IDのネットワーク（頭が hw_ なら高速道路、それ以外は鉄道）
  static Network networkOf(String segId) =>
      segId.startsWith('hw_') ? Network.expressway : Network.rail;

  /// 区間IDを取り込んでよいか。書き出したときの版 [backupVersions] が履歴にあるのに、
  /// 今の区間にも引き継ぎ表にもない ID は壊れている。版が分からなければ残す
  bool isKnownSegment(String segId, Map<Network, String?> backupVersions) {
    final n = networkOf(segId);
    final c = segments[n];
    if (c == null) return true;
    return c.exists(segId) || !c.versions.contains(backupVersions[n]);
  }

  /// 地域の ID を取り込んでよいか。
  /// - 都道府県（PREF:01〜PREF:47）は、その範囲にない ID が壊れている
  /// - 都市圏の ID には版が付いているので（UEA2020:13100）、今の版なのに一覧にない ID は壊れている。
  ///   ほかの版の ID は残す
  bool isKnownArea(String areaId) {
    if (areaId.startsWith('${PrefectureInfo.idPrefix}:')) {
      return PrefectureInfo.isValidId(areaId);
    }
    return areaExists(areaId) || !areaId.startsWith('$areaVersion:');
  }
}

/// バックアップの読み込み結果（取り込んだ件数と、壊れていて除いた件数）
@immutable
class ImportResult {
  const ImportResult({
    required this.areas,
    required this.rides,
    this.visits = 0,
    required this.brokenAreas,
    required this.brokenRides,
  });

  final int areas;
  final int rides;

  /// 訪問の履歴の件数
  final int visits;
  final int brokenAreas;
  final int brokenRides;
}
