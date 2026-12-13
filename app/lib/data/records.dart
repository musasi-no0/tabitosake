import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'areas.dart';
import 'database.dart';
import 'expressway_graph.dart';
import 'line_graph.dart';
import 'rail_graph.dart';
import 'visit_status.dart';

/// 訪問の記録1件（都道府県・都市圏）。日付は覚えていなければ null。
/// 旅行のIDが null なら地図の記録（docs/visit-history-design.md）
@immutable
class VisitEntry {
  const VisitEntry({
    required this.id,
    required this.areaId,
    required this.status,
    this.date,
    this.memo = '',
    this.tripId,
  });

  final int id;
  final String areaId;
  final VisitStatus status;
  final DateTime? date;
  final String memo;
  final String? tripId;

  /// 地図の記録か（旅行の記録でない）
  bool get isManual => tripId == null;

  VisitEntry copyWith({VisitStatus? status, DateTime? date, String? memo}) =>
      VisitEntry(
        id: id,
        areaId: areaId,
        status: status ?? this.status,
        date: date ?? this.date,
        memo: memo ?? this.memo,
        tripId: tripId,
      );

  VisitEntry withoutDate() => VisitEntry(
    id: id,
    areaId: areaId,
    status: status,
    memo: memo,
    tripId: tripId,
  );

  /// 新しい順（日付のない記録は最後、同じなら後から足した順）
  static int newestFirst(VisitEntry a, VisitEntry b) =>
      _newestFirst(a.date, b.date, a.id, b.id);
}

/// 乗車・走行の記録1件（鉄道・高速道路の区間）。日付は覚えていなければ null。
/// 旅行のIDが null なら地図の記録
@immutable
class RideEntry {
  const RideEntry({
    required this.id,
    required this.segId,
    this.date,
    this.memo = '',
    this.tripId,
  });

  final int id;
  final String segId;
  final DateTime? date;
  final String memo;
  final String? tripId;

  /// 地図の記録か（旅行の記録でない）
  bool get isManual => tripId == null;

  RideEntry copyWith({DateTime? date, String? memo}) => RideEntry(
    id: id,
    segId: segId,
    date: date ?? this.date,
    memo: memo ?? this.memo,
    tripId: tripId,
  );

  RideEntry withoutDate() =>
      RideEntry(id: id, segId: segId, memo: memo, tripId: tripId);

  /// 新しい順（日付のない記録は最後、同じなら後から足した順）
  static int newestFirst(RideEntry a, RideEntry b) =>
      _newestFirst(a.date, b.date, a.id, b.id);
}

int _newestFirst(DateTime? da, DateTime? db, int ia, int ib) {
  if (da == null || db == null) {
    if (da != db) return da == null ? 1 : -1;
  } else if (da != db) {
    return db.compareTo(da);
  }
  return ib.compareTo(ia);
}

/// 一番古い日付の記録（日付のある記録がなければ、日付のない記録）
T? _earliest<T>(Iterable<T> entries, DateTime? Function(T) date) {
  T? best;
  for (final e in entries) {
    final d = date(e);
    if (best == null) {
      best = e;
      continue;
    }
    final bd = date(best);
    if (d != null && (bd == null || d.isBefore(bd))) best = e;
  }
  return best;
}

/// 地域の段階の下限（段階のボタンで下げられない段階）と、その元になった記録
@immutable
class StatusFloor {
  const StatusFloor(this.status, this.visits, this.childAreas);

  /// 下限の段階（下限がなければ null）
  final VisitStatus? status;

  /// 下限の元になった記録（下限と同じ段階のもの）
  final List<VisitEntry> visits;

  /// 下限の元になった都市圏（都道府県の下限のとき。中心都市がその都道府県にある都市圏）
  final List<String> childAreas;
}

/// 個人の記録（都道府県・都市圏の訪問、鉄道・高速道路の乗車・走行、地域のメモ）。
///
/// 訪問・乗車は1回ごとの記録として持ち、地図の色（段階）・乗車済み・初乗車日などは記録から計算する
/// （docs/visit-history-design.md）。旅行のIDが null の記録が地図の記録で、地図の操作はこれだけを変える。
/// 鉄道と高速道路の区間は区間IDの頭（seg_・hw_）で分かれるので、同じ表に持つ。
///
/// 端末内 DB に保存し、画面にはメモリ上の写しを見せる。変更はすぐ DB に書き込み、
/// 直前の変更は [undo] で取り消せる（S-3-3）。
class RecordsStore extends ChangeNotifier {
  RecordsStore(this._db);

  /// 記録の引き継ぎを済ませた区間データの版（ネットワークごと。鉄道は rail_migrated_version）
  static String _migratedKey(Network n) => '${n.name}_migrated_version';

  final AppDatabase _db;

  /// 訪問の記録（id → 記録）と、地域ごとの一覧
  final Map<int, VisitEntry> _visits = {};
  Map<String, List<VisitEntry>> _visitsByArea = const {};

  /// 乗車・走行の記録（id → 記録）と、区間ごとの一覧
  final Map<int, RideEntry> _rides = {};
  Map<String, List<RideEntry>> _ridesBySeg = const {};

  /// 地域のメモ
  final Map<String, String> _notes = {};

  /// 都道府県 → 中心都市がその都道府県にある都市圏（[setAreaParents] で渡す）
  Map<String, List<String>> _childAreas = const {};

  /// 地図の色に使う段階（記録と、都道府県なら都市圏から来る段階のうち一番上）
  Map<String, VisitStatus> _status = const {};

  /// 乗車済み・走行済みの区間（記録が1つでもある区間）
  Set<String> _ridden = const {};

  /// 取り消し用: 直前の変更を元に戻す処理
  Future<void> Function()? _undo;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime? _day(DateTime? d) => d == null ? null : _dateOnly(d);

  // ------------------------------------------------------------ 計算で出す値

  void _recomputeVisits() {
    final byArea = <String, List<VisitEntry>>{};
    for (final v in _visits.values) {
      byArea.putIfAbsent(v.areaId, () => []).add(v);
    }
    for (final l in byArea.values) {
      l.sort(VisitEntry.newestFirst);
    }
    _visitsByArea = byArea;
    final out = <String, VisitStatus>{
      for (final MapEntry(key: id, value: vs) in byArea.entries)
        id: VisitStatus.top(vs.map((v) => v.status).toSet())!,
    };
    _childAreas.forEach((pref, children) {
      final ls = {?out[pref], for (final c in children) ?out[c]};
      if (VisitStatus.top(ls) case final s?) out[pref] = s;
    });
    _status = out;
  }

  void _recomputeRides() {
    final bySeg = <String, List<RideEntry>>{};
    for (final r in _rides.values) {
      bySeg.putIfAbsent(r.segId, () => []).add(r);
    }
    for (final l in bySeg.values) {
      l.sort(RideEntry.newestFirst);
    }
    _ridesBySeg = bySeg;
    _ridden = Set.unmodifiable(bySeg.keys);
  }

  // ------------------------------------------------------------ 地域（都道府県・都市圏）

  /// 地域の段階（地図の色）。未踏なら null
  VisitStatus? status(String areaId) => _status[areaId];

  /// 地域の訪問の記録（新しい順）
  List<VisitEntry> visitsOf(String areaId) =>
      List.unmodifiable(_visitsByArea[areaId] ?? const []);

  /// 地域のメモ
  String memo(String areaId) => _notes[areaId] ?? '';

  /// 日付のない地図の記録（段階のボタンで変える記録。地域ごとに1つまで）
  VisitEntry? quickVisit(String areaId) => _visitsByArea[areaId]
      ?.where((v) => v.isManual && v.date == null)
      .firstOrNull;

  /// 今の段階（地域自身の記録のうち一番上）の記録のうち、一番古い日付のもの。
  /// 「その段階になった日」の元になる記録
  VisitEntry? reachedVisit(String areaId) {
    final vs = _visitsByArea[areaId];
    if (vs == null) return null;
    final top = VisitStatus.top(vs.map((v) => v.status).toSet());
    return _earliest(vs.where((v) => v.status == top), (v) => v.date);
  }

  /// 都市圏 → 中心都市の都道府県の対応を渡す。都道府県の段階は、中心都市がその都道府県にある
  /// 都市圏の段階より下にならない（docs/visit-history-design.md）
  void setAreaParents(Map<String, String> parentOf) {
    final children = <String, List<String>>{};
    parentOf.forEach(
      (area, pref) => children.putIfAbsent(pref, () => []).add(area),
    );
    _childAreas = children;
    _recomputeVisits();
    notifyListeners();
  }

  /// 段階のボタンで下げられない段階と、その元になった記録（日付のない地図の記録以外の記録と、
  /// 都道府県なら都市圏）
  StatusFloor floorOf(String areaId) {
    final quick = quickVisit(areaId);
    final visits = [
      for (final v in visitsOf(areaId))
        if (v.id != quick?.id) v,
    ];
    final children = [
      for (final c in _childAreas[areaId] ?? const <String>[])
        if (_status[c] != null) c,
    ];
    final top = VisitStatus.top({
      ...visits.map((v) => v.status),
      ...children.map((c) => _status[c]!),
    });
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

  /// 段階（[status]）ごとの area_id 一覧（地図の色分け用）
  Map<VisitStatus, List<String>> areasByTopStatus() {
    final out = {for (final s in VisitStatus.values) s: <String>[]};
    _status.forEach((id, s) => out[s]!.add(id));
    return out;
  }

  /// 段階のボタン: 日付のない地図の記録の段階を [s] にする（なければ作る。null なら消す）。
  /// [date] を渡すと、日付のない記録の代わりにその日の記録を足す（記録がまだない地域で、
  /// 「記録するときの訪問日」を選んでいたとき）
  Future<void> setStatus(String areaId, VisitStatus? s, {DateTime? date}) =>
      setStatusMany([areaId], s, date: date);

  /// [areaIds] のすべてで [setStatus] を行う。まとめて元に戻せる。記録が変わった地域の数を返す
  Future<int> setStatusMany(
    Iterable<String> areaIds,
    VisitStatus? s, {
    DateTime? date,
  }) async {
    final d = _day(date);
    final put = <int, VisitEntry?>{};
    final add = <VisitEntry>[];
    var changed = 0;
    for (final id in areaIds) {
      final quick = quickVisit(id);
      if (s == null) {
        if (quick == null) continue;
        put[quick.id] = null;
      } else if (d != null) {
        if (hasVisitOn(id, s, d)) continue;
        add.add(VisitEntry(id: 0, areaId: id, status: s, date: d));
        // 日付付きの記録ができたら、段階がそれ以下の日付のない記録は中身がなくなるので消す
        if (quick != null && quick.status.index <= s.index) {
          put[quick.id] = null;
        }
      } else if (quick == null) {
        add.add(VisitEntry(id: 0, areaId: id, status: s));
      } else if (quick.status != s) {
        put[quick.id] = quick.copyWith(status: s);
      } else {
        continue;
      }
      changed++;
    }
    await _changeVisits(put: put, add: add);
    return changed;
  }

  /// その地域に、段階 [s]・日付 [d] の地図の記録がもうあるか
  bool hasVisitOn(String areaId, VisitStatus s, DateTime d) =>
      (_visitsByArea[areaId] ?? const []).any(
        (v) => v.isManual && v.status == s && v.date == _dateOnly(d),
      );

  /// 「その段階になった日」を変える。元になる記録（[reachedVisit]）が地図の記録ならその日付を、
  /// 旅行の記録なら今の段階の地図の記録を足す。null なら元になる記録の日付を消す
  Future<void> setReachedDate(String areaId, DateTime? date) async {
    final v = reachedVisit(areaId);
    if (v == null) return;
    final d = _day(date);
    if (!v.isManual) {
      if (d != null) await addVisit(areaId, v.status, date: d);
      return;
    }
    if (v.date == d) return;
    if (d == null) {
      // 日付なしの地図の記録は1つまで。もうあれば、こちらは消す
      final quick = quickVisit(areaId);
      await _changeVisits(put: {v.id: quick == null ? v.withoutDate() : null});
      return;
    }
    await _changeVisits(put: {v.id: v.copyWith(date: d)});
  }

  /// 地図の記録を足す（「記録を追加」）。元に戻すと消える
  Future<void> addVisit(
    String areaId,
    VisitStatus status, {
    DateTime? date,
    String memo = '',
  }) {
    final d = _day(date);
    final quick = quickVisit(areaId);
    return _changeVisits(
      add: [
        VisitEntry(
          id: 0,
          areaId: areaId,
          status: status,
          date: d,
          memo: memo.trim(),
        ),
      ],
      put: {
        // 日付付きの記録ができたら、段階がそれ以下の日付のない記録は中身がなくなるので消す
        if (d != null && quick != null && quick.status.index <= status.index)
          quick.id: null,
      },
    );
  }

  /// 訪問の記録を書き換える（id で引く）
  Future<void> updateVisit(VisitEntry e) => _changeVisits(
    put: {
      e.id: VisitEntry(
        id: e.id,
        areaId: e.areaId,
        status: e.status,
        date: _day(e.date),
        memo: e.memo.trim(),
        tripId: e.tripId,
      ),
    },
  );

  /// 訪問の記録を消す
  Future<void> deleteVisit(int id) => _changeVisits(put: {id: null});

  Future<void> setMemo(String areaId, String memo) async {
    final m = memo.trim();
    final before = _notes[areaId] ?? '';
    if (m == before) return;
    _undo = () => setMemo(areaId, before);
    if (m.isEmpty) {
      _notes.remove(areaId);
    } else {
      _notes[areaId] = m;
    }
    notifyListeners();
    if (m.isEmpty) {
      await (_db.delete(
        _db.areaNotes,
      )..where((t) => t.areaId.equals(areaId))).go();
    } else {
      await _db
          .into(_db.areaNotes)
          .insertOnConflictUpdate(
            AreaNotesCompanion.insert(
              areaId: areaId,
              memo: m,
              updatedAt: DateTime.now(),
            ),
          );
    }
  }

  /// 訪問の記録をまとめて足す・書き換える・消す（[put] の null は消す）。元に戻すと、まとめて戻る
  Future<void> _changeVisits({
    Map<int, VisitEntry?> put = const {},
    List<VisitEntry> add = const [],
  }) async {
    if (put.isEmpty && add.isEmpty) return;
    final now = DateTime.now();
    final added = <int>[];
    await _db.transaction(() async {
      for (final e in add) {
        added.add(
          await _db.into(_db.visits).insert(_visitRow(e, now, withId: false)),
        );
      }
      for (final MapEntry(key: id, value: e) in put.entries) {
        if (e == null) {
          await (_db.delete(_db.visits)..where((t) => t.id.equals(id))).go();
        } else {
          await _db.into(_db.visits).insertOnConflictUpdate(_visitRow(e, now));
        }
      }
    });
    final before = {for (final id in put.keys) id: _visits[id]};
    put.forEach((id, e) => e == null ? _visits.remove(id) : _visits[id] = e);
    for (final (i, e) in add.indexed) {
      final id = added[i];
      _visits[id] = VisitEntry(
        id: id,
        areaId: e.areaId,
        status: e.status,
        date: e.date,
        memo: e.memo,
        tripId: e.tripId,
      );
    }
    _undo = () =>
        _changeVisits(put: {...before, for (final id in added) id: null});
    _recomputeVisits();
    notifyListeners();
  }

  static VisitsCompanion _visitRow(
    VisitEntry e,
    DateTime now, {
    bool withId = true,
  }) => VisitsCompanion.insert(
    id: withId ? Value(e.id) : const Value.absent(),
    areaId: e.areaId,
    status: e.status.key,
    visitedOn: Value(e.date),
    memo: Value(e.memo),
    tripId: Value(e.tripId),
    updatedAt: now,
  );

  // ------------------------------------------------------------ 区間（鉄道・高速道路）

  /// 乗車済み・走行済みの区間（記録が1つでもある区間）
  Set<String> get riddenSegments => _ridden;

  /// 乗車済み・走行済みか（記録が1つでもある）
  bool isRidden(String segId) => _ridden.contains(segId);

  /// 区間の乗車・走行の記録（新しい順）
  List<RideEntry> ridesOf(String segId) =>
      List.unmodifiable(_ridesBySeg[segId] ?? const []);

  /// 一番古い日付の記録（初乗車日の元になる記録）
  RideEntry? firstRide(String segId) =>
      _earliest(_ridesBySeg[segId] ?? const <RideEntry>[], (r) => r.date);

  /// 区間の初乗車日・初走行日（記録のうち一番古い日付。日付のある記録がなければ null）
  DateTime? rideDate(String segId) => firstRide(segId)?.date;

  /// 日付 [d] の地図の記録がもうあるか
  bool hasRideOn(String segId, DateTime d) => (_ridesBySeg[segId] ?? const [])
      .any((r) => r.isManual && r.date == _dateOnly(d));

  /// 地図の記録がある区間（未乗に戻すで消せる記録がある）か
  bool hasManualRide(String segId) =>
      (_ridesBySeg[segId] ?? const []).any((r) => r.isManual);

  /// 区間を乗車済みにする（[ridden] が false なら、地図の記録をすべて消して未乗に戻す）。
  /// 乗車済みにするとき [on] を渡すと、その日の地図の記録を足す（その日の記録がある区間は飛ばす）。
  /// 渡さなければ、未乗の区間に日付のない記録を足す
  Future<void> setRidden(
    Iterable<String> segIds,
    bool ridden, {
    DateTime? on,
  }) async {
    final d = _day(on);
    final put = <int, RideEntry?>{};
    final add = <RideEntry>[];
    for (final id in segIds.toSet()) {
      final rides = _ridesBySeg[id] ?? const <RideEntry>[];
      if (!ridden) {
        for (final r in rides) {
          if (r.isManual) put[r.id] = null;
        }
      } else if (d != null) {
        if (hasRideOn(id, d)) continue;
        add.add(RideEntry(id: 0, segId: id, date: d));
        // 日付付きの記録ができたら、日付のない地図の記録は中身がなくなるので消す
        for (final r in rides) {
          if (r.isManual && r.date == null) put[r.id] = null;
        }
      } else if (rides.isEmpty) {
        add.add(RideEntry(id: 0, segId: id));
      }
    }
    await _changeRides(put: put, add: add);
  }

  /// 地図の記録を足す（「記録を追加」）。日付付きなら、日付のない地図の記録は消す
  Future<void> addRide(String segId, {DateTime? date, String memo = ''}) {
    final d = _day(date);
    return _changeRides(
      add: [RideEntry(id: 0, segId: segId, date: d, memo: memo.trim())],
      put: {
        if (d != null)
          for (final r in _ridesBySeg[segId] ?? const <RideEntry>[])
            if (r.isManual && r.date == null) r.id: null,
      },
    );
  }

  /// 初乗車日・初走行日を変える。元になる記録（[firstRide]）が地図の記録ならその日付を、
  /// 旅行の記録ならその日の地図の記録を足す。null なら元になる記録の日付を消す
  Future<void> setFirstRideDate(String segId, DateTime? date) async {
    final r = firstRide(segId);
    if (r == null) return;
    final d = _day(date);
    if (!r.isManual) {
      if (d != null) await addRide(segId, date: d);
      return;
    }
    if (r.date == d) return;
    if (d == null) {
      // 日付なしの地図の記録は1つまで。もうあれば、こちらは消す
      final hasQuick = (_ridesBySeg[segId] ?? const []).any(
        (x) => x.isManual && x.date == null,
      );
      await _changeRides(put: {r.id: hasQuick ? null : r.withoutDate()});
      return;
    }
    await _changeRides(put: {r.id: r.copyWith(date: d)});
  }

  /// 乗車・走行の記録を書き換える（id で引く）
  Future<void> updateRide(RideEntry e) => _changeRides(
    put: {
      e.id: RideEntry(
        id: e.id,
        segId: e.segId,
        date: _day(e.date),
        memo: e.memo.trim(),
        tripId: e.tripId,
      ),
    },
  );

  /// 乗車・走行の記録を消す
  Future<void> deleteRide(int id) => _changeRides(put: {id: null});

  /// 乗車・走行の記録をまとめて消す。元に戻すと、まとめて戻る
  Future<void> deleteRides(Iterable<int> ids) =>
      _changeRides(put: {for (final id in ids) id: null});

  /// 乗車・走行の記録をまとめて足す・書き換える・消す（[put] の null は消す）。まとめて元に戻せる
  Future<void> _changeRides({
    Map<int, RideEntry?> put = const {},
    List<RideEntry> add = const [],
  }) async {
    if (put.isEmpty && add.isEmpty) return;
    final now = DateTime.now();
    final added = <int>[];
    await _db.transaction(() async {
      for (final e in add) {
        added.add(
          await _db.into(_db.rides).insert(_rideRow(e, now, withId: false)),
        );
      }
      for (final MapEntry(key: id, value: e) in put.entries) {
        if (e == null) {
          await (_db.delete(_db.rides)..where((t) => t.id.equals(id))).go();
        } else {
          await _db.into(_db.rides).insertOnConflictUpdate(_rideRow(e, now));
        }
      }
    });
    final before = {for (final id in put.keys) id: _rides[id]};
    put.forEach((id, e) => e == null ? _rides.remove(id) : _rides[id] = e);
    for (final (i, e) in add.indexed) {
      final id = added[i];
      _rides[id] = RideEntry(
        id: id,
        segId: e.segId,
        date: e.date,
        memo: e.memo,
        tripId: e.tripId,
      );
    }
    _undo = () =>
        _changeRides(put: {...before, for (final id in added) id: null});
    _recomputeRides();
    notifyListeners();
  }

  static RidesCompanion _rideRow(
    RideEntry e,
    DateTime now, {
    bool withId = true,
  }) => RidesCompanion.insert(
    id: withId ? Value(e.id) : const Value.absent(),
    segId: e.segId,
    riddenOn: Value(e.date),
    memo: Value(e.memo),
    tripId: Value(e.tripId),
    updatedAt: now,
  );

  /// データの作り直しで区間IDが変わったとき、古いIDの乗車記録を今の区間に移す。
  /// 今の区間は、乗車済みの古い区間との重なりが長さの半分以上あれば乗車済みにする（日付のない記録）。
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
    if (added.isNotEmpty) {
      await setRidden(added, true);
      _undo = null;
    }
    await _db.setMeta(key, graph.version);
    return added.length;
  }

  // ------------------------------------------------------------ 共通

  bool get canUndo => _undo != null;

  /// 「元に戻す」を出さなくする（画面を開き直したときなど、前の操作を取り消させない）
  void forgetUndo() {
    if (_undo == null) return;
    _undo = null;
    notifyListeners();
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

  /// DB から読み込む
  Future<void> load() async {
    _visits
      ..clear()
      ..addAll({
        for (final r in await _db.select(_db.visits).get())
          if (VisitStatus.fromKey(r.status) case final s?)
            r.id: VisitEntry(
              id: r.id,
              areaId: r.areaId,
              status: s,
              date: _day(r.visitedOn),
              memo: r.memo,
              tripId: r.tripId,
            ),
      });
    _rides
      ..clear()
      ..addAll({
        for (final r in await _db.select(_db.rides).get())
          r.id: RideEntry(
            id: r.id,
            segId: r.segId,
            date: _day(r.riddenOn),
            memo: r.memo,
            tripId: r.tripId,
          ),
      });
    _notes
      ..clear()
      ..addAll({
        for (final r in await _db.select(_db.areaNotes).get()) r.areaId: r.memo,
      });
    _recomputeVisits();
    _recomputeRides();
    notifyListeners();
  }

  // ------------------------------------------------------------ バックアップ（S-6-1）

  static const backupFormat = 'tabitosake-backup';

  /// PoC（geometric-history）のバックアップの形式名。PoC から記録を移すために読み込める
  static const legacyBackupFormat = 'geometric-history-backup';

  /// バックアップの形式の版。2: 訪問・乗車を1回ごとの記録で持つ（版1も読める）
  static const backupVersion = 2;

  /// 読み込めるバックアップの大きさと件数の上限（2026-11-27 決定。今の記録は都市圏約200件・区間約4,500件）
  static const maxBackupBytes = 10 * 1024 * 1024;
  static const maxBackupEntries = 50000;

  /// メモの長さの上限（文字数）。異常に大きなファイルで DB や画面が重くならないようにする
  static const maxMemoLength = 10000;

  /// すべての記録を JSON にする。[data] は書き出したときのデータの版で、読み込むときに
  /// 区間ID・都市圏IDを確かめるのに使う
  Future<String> exportJson(DataVersions data) async {
    final visits = await _db.select(_db.visits).get();
    final rides = await _db.select(_db.rides).get();
    final notes = await _db.select(_db.areaNotes).get();
    final trips = await _db.select(_db.trips).get();
    return const JsonEncoder.withIndent(' ').convert({
      'format': backupFormat,
      'version': backupVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'data': {
        'rail': data.rail,
        'expressway': data.expressway,
        'areas': data.areas,
      },
      'trips': [
        for (final t in trips)
          {
            'trip_id': t.id,
            'title': t.title,
            'starts_on': t.startsOn?.toIso8601String(),
            'ends_on': t.endsOn?.toIso8601String(),
            'memo': t.memo,
            'updated_at': t.updatedAt.toIso8601String(),
          },
      ],
      'visits': [
        for (final v in visits)
          {
            'area_id': v.areaId,
            'status': v.status,
            'visited_on': v.visitedOn?.toIso8601String(),
            'memo': v.memo,
            'trip_id': v.tripId,
            'updated_at': v.updatedAt.toIso8601String(),
          },
      ],
      'area_notes': [
        for (final n in notes)
          {
            'area_id': n.areaId,
            'memo': n.memo,
            'updated_at': n.updatedAt.toIso8601String(),
          },
      ],
      'rides': [
        for (final r in rides)
          {
            'seg_id': r.segId,
            'ridden_on': r.riddenOn?.toIso8601String(),
            'memo': r.memo,
            'trip_id': r.tripId,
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
  ///
  /// 版1（地域ごとの段階フラグ `areas`、区間ごとに1件の `rides`、`visits`、`ride_history`）も読む。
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
    if (version > backupVersion) {
      throw const FormatException('新しい版のアプリで作られたバックアップです');
    }
    final data = j['data'] is Map ? j['data'] as Map : const {};
    String? dataVersion(String key) =>
        data[key] is String ? data[key] as String : null;
    final backupVersions = {
      for (final n in Network.values) n: dataVersion(n.name),
    };

    final now = DateTime.now();
    final trips = <TripsCompanion>[];
    final visits = <VisitsCompanion>[];
    final rides = <RidesCompanion>[];
    final notes = <String, AreaNotesCompanion>{};
    var brokenAreas = 0, brokenRides = 0;

    String memoOf(Map<String, dynamic> e, String what) {
      final memo = e['memo'] ?? '';
      if (memo is! String || memo.length > maxMemoLength) {
        throw FormatException('$whatのメモが読めません');
      }
      return memo;
    }

    // 旅行（記録が指す旅行がファイルの中にあるかを確かめる）
    final tripIds = <String>{};
    for (final e in _entries(j, 'trips')) {
      final id = e['trip_id'];
      if (id is! String || !_tripIdPattern.hasMatch(id) || !tripIds.add(id)) {
        throw const FormatException('旅行の trip_id が読めません');
      }
      final title = e['title'];
      if (title is! String || title.length > maxMemoLength) {
        throw FormatException('旅行（$id）のタイトルが読めません');
      }
      trips.add(
        TripsCompanion.insert(
          id: id,
          title: title,
          startsOn: Value(_date(e, 'starts_on')),
          endsOn: Value(_date(e, 'ends_on')),
          memo: Value(memoOf(e, '旅行（$id）')),
          updatedAt: _date(e, 'updated_at') ?? now,
        ),
      );
    }
    String? tripOf(Map<String, dynamic> e) {
      final t = e['trip_id'];
      if (t == null) return null;
      if (t is! String || !tripIds.contains(t)) {
        throw const FormatException('記録の trip_id がファイルの旅行にありません');
      }
      return t;
    }

    String areaIdOf(Map<String, dynamic> e) {
      final id = e['area_id'];
      if (id is! String || !_areaIdPattern.hasMatch(id)) {
        throw const FormatException('area_id の形式が正しくありません');
      }
      return id;
    }

    String segIdOf(Map<String, dynamic> e) {
      final id = e['seg_id'];
      if (id is! String || !_segIdPattern.hasMatch(id)) {
        throw const FormatException('seg_id の形式が正しくありません');
      }
      return id;
    }

    void addNote(String id, String memo, DateTime? updated) {
      if (memo.trim().isEmpty) return;
      if (notes.containsKey(id)) throw FormatException('$id のメモが2回出てきます');
      notes[id] = AreaNotesCompanion.insert(
        areaId: id,
        memo: memo,
        updatedAt: updated ?? now,
      );
    }

    // 版1: 地域ごとの記録（段階フラグ・メモ・訪問日）
    final seenAreas = <String>{};
    for (final e in _entries(j, 'areas')) {
      final id = areaIdOf(e);
      if (!seenAreas.add(id)) throw FormatException('$id が2回出てきます');
      if (!check.isKnownArea(id)) {
        brokenAreas++;
        continue;
      }
      bool flag(String key) => switch (e[key]) {
        null => false,
        final bool b => b,
        _ => throw FormatException('都市圏 $id の $key が真偽値ではありません'),
      };
      final top = VisitStatus.top({
        for (final s in VisitStatus.values)
          if (flag(s.key)) s,
      });
      final updated = _date(e, 'updated_at');
      addNote(id, memoOf(e, '都市圏 $id '), updated);
      if (top == null) continue;
      visits.add(
        VisitsCompanion.insert(
          areaId: id,
          status: top.key,
          visitedOn: Value(_date(e, 'visited_on')),
          updatedAt: updated ?? now,
        ),
      );
    }
    for (final e in _entries(j, 'area_notes')) {
      final id = areaIdOf(e);
      if (!check.isKnownArea(id)) {
        brokenAreas++;
        continue;
      }
      addNote(id, memoOf(e, '$id '), _date(e, 'updated_at'));
    }
    for (final e in _entries(j, 'visits')) {
      final id = areaIdOf(e);
      if (!check.isKnownArea(id)) {
        brokenAreas++;
        continue;
      }
      final status = e['status'];
      if (status is! String || VisitStatus.fromKey(status) == null) {
        throw FormatException('訪問の記録（$id）の段階が読めません');
      }
      visits.add(
        VisitsCompanion.insert(
          areaId: id,
          status: status,
          visitedOn: Value(_date(e, 'visited_on')),
          memo: Value(memoOf(e, '訪問の記録（$id）')),
          tripId: Value(tripOf(e)),
          updatedAt: _date(e, 'updated_at') ?? now,
        ),
      );
    }
    // 版1の ride_history（試作の版で書き出したもの）も、版2の rides と同じ形で読む
    for (final key in ['rides', 'ride_history']) {
      for (final e in _entries(j, key)) {
        final id = segIdOf(e);
        if (!check.isKnownSegment(id, backupVersions)) {
          brokenRides++;
          continue;
        }
        rides.add(
          RidesCompanion.insert(
            segId: id,
            riddenOn: Value(_date(e, 'ridden_on')),
            memo: Value(memoOf(e, '乗車の記録（$id）')),
            tripId: Value(tripOf(e)),
            updatedAt: _date(e, 'updated_at') ?? now,
          ),
        );
      }
    }

    await _db.transaction(() async {
      await _db.delete(_db.visits).go();
      await _db.delete(_db.rides).go();
      await _db.delete(_db.areaNotes).go();
      await _db.delete(_db.trips).go();
      await _db.batch((b) {
        b.insertAll(_db.trips, trips);
        b.insertAll(_db.visits, visits);
        b.insertAll(_db.rides, rides);
        b.insertAll(_db.areaNotes, notes.values);
      });
    });
    _undo = null;
    await load();
    return ImportResult(
      visits: visits.length,
      rides: rides.length,
      notes: notes.length,
      trips: trips.length,
      brokenAreas: brokenAreas,
      brokenRides: brokenRides,
    );
  }

  /// 都市圏ID（例: UEA2020:13100）・区間ID（鉄道 seg_0015320f6607、高速道路 hw_000883e5a442）・
  /// 旅行ID（trip_ ＋ UUID）の形式
  static final _areaIdPattern = RegExp(
    r'^[A-Za-z0-9]{1,16}:[A-Za-z0-9]{1,16}$',
  );
  static final _segIdPattern = RegExp(r'^(seg|hw)_[0-9a-f]{12}$');
  static final _tripIdPattern = RegExp(r'^trip_[0-9a-f-]{36}$');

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

  static DateTime? _date(Map<String, dynamic> e, String key) {
    final v = e[key];
    if (v == null) return null;
    final d = v is String ? DateTime.tryParse(v) : null;
    if (d == null) throw FormatException('$key の日時が読めません');
    return d;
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
    required this.visits,
    required this.rides,
    this.notes = 0,
    this.trips = 0,
    required this.brokenAreas,
    required this.brokenRides,
  });

  /// 訪問の記録の件数
  final int visits;

  /// 乗車・走行の記録の件数
  final int rides;

  /// 地域のメモの件数
  final int notes;

  /// 旅行の件数
  final int trips;
  final int brokenAreas;
  final int brokenRides;
}
