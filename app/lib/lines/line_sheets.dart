import 'package:material_ui/material_ui.dart';

import '../data/line_graph.dart';
import '../data/records.dart';
import '../widgets/date_field.dart';

/// 地図上で区間を強調表示し、その範囲に地図を合わせる処理（MapScreen が渡す）
typedef HighlightSegments = Future<void> Function(List<LineSegment> segments);

String _km(double v) => '${v.toStringAsFixed(1)} km';

/// 範囲の表示名（「A ～ B」、支線があれば添える）
String _runLabel(LineRun run, LineRoute route) {
  if (route.isClosed && run.ends.every((e) => e.isEmpty)) return '廃線区間';
  String name(String n) => n.isEmpty ? '（分岐）' : n;
  final e = run.ends;
  final main = '${name(e[0])} ～ ${name(e.length > 1 ? e[1] : e[0])}';
  return e.length > 2
      ? '$main（支線 ${e.sublist(2).map(name).join('・')} 方面を含む）'
      : main;
}

/// タップした路線の乗車・走行状況（S-4-2）。鉄道と高速道路で共通（言葉は [Network] から取る）。
/// 路線全体の乗車済み・未乗の範囲を示し、タップした区間だけを切り替えることもできる。
/// 未乗の区間をタップしたときは、その未乗の範囲だけを強調して、まとめて乗車済みにできる（消し込み用）。
class SegmentSheet extends StatefulWidget {
  const SegmentSheet({
    super.key,
    required this.segment,
    required this.graph,
    required this.store,
    required this.highlight,
    required this.onPickRange,
  });

  /// タップした区間
  final LineSegment segment;
  final LineGraph graph;
  final RecordsStore store;
  final HighlightSegments highlight;

  /// 「この路線で区間を指定」が押されたとき
  final void Function(LineRoute route) onPickRange;

  @override
  State<SegmentSheet> createState() => _SegmentSheetState();
}

class _SegmentSheetState extends State<SegmentSheet> {
  /// true: タップした区間を含む未乗の範囲だけを強調する / false: 路線全体
  bool _unriddenOnly = false;

  /// 「この未乗区間を乗車済みにする」で一緒に付ける乗車日
  DateTime? _runDate;

  /// タップした区間を乗車済みにするとき（スイッチを入れたとき）に一緒に付ける乗車日
  DateTime? _segmentDate;

  /// 直前の操作の結果（押すと未乗区間が消えて表示が変わるので、何が起きたかを出す）
  String? _result;

  LineRoute get _route => widget.segment.route;
  Network get _net => widget.graph.network;

  /// タップした区間を含む未乗の範囲（タップした区間が乗車済みなら null）
  LineRun? _unriddenRun(Set<String> ridden) {
    if (ridden.contains(widget.segment.id)) return null;
    final unridden = {
      for (final s in _route.segments)
        if (!ridden.contains(s.id)) s.id,
    };
    return widget.graph
        .runs(_route, unridden)
        .where((r) => r.segments.contains(widget.segment))
        .firstOrNull;
  }

  /// 乗車の記録を足す・直す・消す（地図の記録だけ。旅行の記録は旅行の画面で変える）。
  /// 初乗車日は記録のうち一番古い日付なので、前の日付を足せば自動で変わる
  Future<void> _editRide(RideEntry? ride) async {
    final net = _net;
    final store = widget.store;
    final seg = widget.segment.id;
    final result = await showDialog<_RideEdit>(
      context: context,
      builder: (_) => _RideDialog(
        ride: ride,
        network: net,
        // 同じ日の乗車をもう1つ作らない（直している記録自身の日付は除く）
        exists: (d) => d != ride?.date && store.hasRideOn(seg, d),
      ),
    );
    if (result == null || !mounted) return;
    final d = result.date;
    if (result.delete) {
      await store.deleteRide(ride!.id);
    } else if (ride == null) {
      await store.addRide(seg, date: d, memo: result.memo);
    } else {
      await store.updateRide(ride.copyWith(date: d, memo: result.memo));
    }
    if (mounted) setState(() => _result = null);
  }

  /// タップした区間の地図の記録をすべて消して未乗に戻す。日付付きの記録があれば確かめる
  Future<void> _unride() async {
    final net = _net;
    final store = widget.store;
    final seg = widget.segment.id;
    final dated = store
        .ridesOf(seg)
        .where((r) => r.isManual && r.date != null)
        .length;
    if (dated > 0) {
      final ok = await confirmUnride(context, net, dated);
      if (ok != true || !mounted) return;
    }
    await store.setRidden([seg], false);
    if (mounted) setState(() => _result = null);
  }

  void _setFocus(bool unriddenOnly) {
    setState(() => _unriddenOnly = unriddenOnly);
    final run = unriddenOnly ? _unriddenRun(widget.store.riddenSegments) : null;
    widget.highlight(run?.segments.toList() ?? _route.segments);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final route = _route;
    final segment = widget.segment;
    final store = widget.store;
    final graph = widget.graph;
    String nodeName(int n) => graph.nodeLabel(n, route);

    final net = _net;
    Widget runList(String title, List<LineRun> runs) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: t.titleSmall),
        if (runs.isEmpty)
          Text('なし', style: t.bodyMedium)
        else
          for (final run in runs)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(_runLabel(run, route))),
                  Text(_km(run.km), style: t.bodySmall),
                ],
              ),
            ),
      ],
    );

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final ridden = store.riddenSegments;
        final unridden = {
          for (final s in route.segments)
            if (!ridden.contains(s.id)) s.id,
        };
        final history = store.ridesOf(segment.id);
        final done = route.riddenKm(ridden);
        final run = _unriddenRun(ridden);
        if (run == null && _unriddenOnly) {
          // 乗車済みにして未乗の範囲がなくなったら、路線全体の表示に戻す
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _unriddenOnly) _setFocus(false);
          });
        }
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.5,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(route.label, style: t.headlineSmall),
                Text(
                  '${route.subtitle}・${net.verb} ${_km(done)} / ${_km(route.km)}'
                  '（${route.km == 0 ? '-' : (done * 100 / route.km).toStringAsFixed(1)}%）',
                  style: t.bodyMedium,
                ),
                if (run != null && !route.isClosed) ...[
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(value: false, label: Text('路線全体')),
                      ButtonSegment(
                        value: true,
                        label: Text('この${net.undone}区間だけ'),
                      ),
                    ],
                    selected: {_unriddenOnly},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => _setFocus(v.first),
                  ),
                ],
                if (_unriddenOnly && run != null) ...[
                  const SizedBox(height: 12),
                  Text('${net.undone}区間', style: t.titleSmall),
                  Row(
                    children: [
                      Expanded(child: Text(_runLabel(run, route))),
                      Text(_km(run.km), style: t.bodySmall),
                    ],
                  ),
                  DateField(
                    label: net.first,
                    dateName: net.first,
                    value: _runDate,
                    onChanged: (d) => setState(() => _runDate = d),
                  ),
                  // 操作のボタンは白地にする（塗りつぶしは「選ばれた状態」に見えるため）
                  OutlinedButton(
                    onPressed: () async {
                      final label = _runLabel(run, route);
                      await store.setRidden(
                        run.segments.map((s) => s.id),
                        true,
                        on: _runDate,
                      );
                      if (!mounted) return;
                      setState(
                        () =>
                            _result = '$label（${_km(run.km)}）を${net.done}にしました',
                      );
                    },
                    child: Text('この${net.undone}区間を${net.done}にする'),
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  runList(net.done, graph.runs(route, ridden)),
                  const SizedBox(height: 8),
                  runList(net.undone, graph.runs(route, unridden)),
                ],
                if (_result case final r?) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.check_circle,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(child: Text(r, style: t.bodyMedium)),
                    ],
                  ),
                ],
                const Divider(height: 24),
                Text('タップした区間', style: t.titleSmall),
                // 「乗車済み」（走行済み）はスイッチの説明なので、スイッチのすぐ左に置く。
                // 切ると、この区間の地図の記録をすべて消す（旅行の記録だけなら消せる記録がないので切れない）
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    !graph.hasNodeNames(segment)
                        ? '廃線区間・${_km(segment.km)}'
                        : '${nodeName(segment.from)} ― ${nodeName(segment.to)}・${_km(segment.km)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(net.done),
                      const SizedBox(width: 8),
                      Switch(
                        value: ridden.contains(segment.id),
                        onChanged:
                            ridden.contains(segment.id) &&
                                !store.hasManualRide(segment.id)
                            ? null
                            : (v) {
                                if (!v) {
                                  _unride();
                                  return;
                                }
                                setState(() => _result = null);
                                store.setRidden(
                                  [segment.id],
                                  true,
                                  on: _segmentDate,
                                );
                              },
                      ),
                    ],
                  ),
                ),
                if (ridden.contains(segment.id) &&
                    !store.hasManualRide(segment.id))
                  Text('旅行の記録があるため、${net.undone}には戻せません', style: t.bodySmall),
                // 日付の欄は常に出す。乗車済みなら初乗車日（記録のうち一番古い日付。直すとその元の
                // 記録を直す）、未乗なら乗車済みにするときに付ける
                if (ridden.contains(segment.id))
                  DateField(
                    label: net.first,
                    dateName: net.first,
                    value: store.rideDate(segment.id),
                    // 記録から計算して出す日付なので、直すだけ（記録を消すのは下の一覧から）
                    clearable: false,
                    onChanged: (d) => store.setFirstRideDate(segment.id, d),
                  )
                else
                  DateField(
                    label: '${net.done}にするときの${net.first}',
                    dateName: net.first,
                    value: _segmentDate,
                    onChanged: (d) => setState(() => _segmentDate = d),
                  ),
                // この区間の記録の一覧（地図の記録も旅行の記録も）。別の日の乗車を足せる
                if (ridden.contains(segment.id)) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(net.history, style: t.titleSmall),
                      const Spacer(),
                      OutlinedButton.icon(
                        onPressed: () => _editRide(null),
                        icon: const Icon(Icons.add),
                        label: const Text('記録を追加'),
                      ),
                    ],
                  ),
                  if (history.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text('なし', style: t.bodyMedium),
                    ),
                  for (final r in history)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.history),
                      title: Text(
                        '${r.date == null ? '日付なし' : dateLabel(r.date!)}'
                        '${r.isManual ? '' : '（旅行）'}',
                      ),
                      subtitle: r.memo.isEmpty ? null : Text(r.memo),
                      trailing: r.isManual ? const Icon(Icons.edit) : null,
                      onTap: r.isManual ? () => _editRide(r) : null,
                    ),
                ],
                Row(
                  children: [
                    if (!route.isClosed)
                      OutlinedButton.icon(
                        onPressed: () =>
                            widget.onPickRange(route), // このシートと差し替わる
                        icon: const Icon(Icons.linear_scale),
                        label: const Text('この路線で区間を指定'),
                      ),
                    const Spacer(),
                    if (store.canUndo)
                      TextButton.icon(
                        onPressed: () async {
                          await store.undo();
                          if (mounted) setState(() => _result = null);
                        },
                        icon: const Icon(Icons.undo),
                        label: const Text('元に戻す'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 駅（IC）を2つ指定して、間の区間をまとめて記録する（S-4-3）。鉄道と高速道路で共通
class RangeSheet extends StatefulWidget {
  const RangeSheet({
    super.key,
    required this.route,
    required this.graph,
    required this.store,
    required this.highlight,
  });

  final LineRoute route;
  final LineGraph graph;
  final RecordsStore store;
  final HighlightSegments highlight;

  @override
  State<RangeSheet> createState() => _RangeSheetState();
}

class _RangeSheetState extends State<RangeSheet> {
  late final List<String> _stations = widget.graph.stationsOf(widget.route);
  String? _from;
  String? _to;
  List<LineSegment> _path = const [];
  Network get _net => widget.graph.network;

  /// 記録する乗車日。選んでいれば、選んだ区間すべてにその日の乗車を記録する
  /// （初めての区間は初乗車日、乗車済みの区間は乗車の履歴）
  DateTime? _date;

  /// 直前の操作の結果（例: 3 区間（12.3 km）を乗車済みにしました）。駅を選び直すと消す
  String? _result;

  @override
  void initState() {
    super.initState();
    widget.highlight(widget.route.segments);
  }

  /// 区間を乗車済みにする（未乗の区間に日付のない記録を足す）。[ridden] が false なら、範囲の
  /// 地図の記録をすべて消して未乗に戻す（日付付きの記録があれば確かめる）。変わった区間の数と距離を出す
  Future<void> _apply(List<LineSegment> segs, bool ridden) async {
    final net = _net;
    final store = widget.store;
    if (!ridden) {
      final dated = [for (final s in segs) ...store.ridesOf(s.id)]
          .where((r) => r.isManual && r.date != null)
          .length;
      if (dated > 0) {
        final ok = await confirmUnride(context, net, dated);
        if (ok != true || !mounted) return;
      }
    }
    final changed = segs
        .where((s) => ridden ? !store.isRidden(s.id) : store.isRidden(s.id))
        .toList();
    await store.setRidden(segs.map((s) => s.id), ridden);
    if (!mounted) return;
    // 旅行の記録がある区間は、地図の記録を消しても乗車済みのまま
    final kept = ridden ? 0 : segs.where((s) => store.isRidden(s.id)).length;
    final done = changed.where((s) => store.isRidden(s.id) == ridden).toList();
    final km = done.fold<double>(0, (a, s) => a + s.km);
    setState(
      () => _result =
          '${done.length} 区間（${_km(km)}）を${ridden ? '${net.done}にしました' : '${net.undone}に戻しました'}'
          '${kept == 0 ? '' : '（$kept 区間は旅行の記録があるため戻せません）'}',
    );
  }

  /// 選んだ区間の地図の記録を、日付を選んでまとめて消す（旅行の記録は消さない）
  Future<void> _deleteHistory(List<LineSegment> segs) async {
    final net = _net;
    final store = widget.store;
    final rides = [for (final s in segs) ...store.ridesOf(s.id)]
        .where((r) => r.isManual);
    final byDate = <DateTime?, List<RideEntry>>{};
    for (final r in rides) {
      byDate.putIfAbsent(r.date, () => []).add(r);
    }
    final dates = byDate.keys.toList()
      ..sort((a, b) => a == null ? 1 : (b == null ? -1 : b.compareTo(a)));
    final picked = await showDialog<Set<DateTime?>>(
      context: context,
      builder: (_) => _PickDatesDialog(
        title: '${net.history}を消す',
        dates: dates,
        counts: {for (final d in dates) d: byDate[d]!.length},
      ),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final ids = [for (final d in picked) ...byDate[d]!.map((r) => r.id)];
    await store.deleteRides(ids);
    if (!mounted) return;
    setState(() => _result = '${ids.length} 件の${net.history}を消しました');
  }

  /// 選んだ区間すべてに、日付 [d] の地図の記録を足す（その日の記録がある区間は飛ばす）。
  /// 初乗車日は記録のうち一番古い日付なので、前の日付なら自動で変わる
  Future<void> _recordOn(List<LineSegment> segs, DateTime d) async {
    final net = _net;
    final store = widget.store;
    final ids = [
      for (final s in segs)
        if (!store.hasRideOn(s.id, d)) s.id,
    ];
    if (ids.isEmpty) return;
    final first = ids.where((id) => !store.isRidden(id)).length;
    await store.setRidden(ids, true, on: d);
    if (!mounted) return;
    setState(
      () => _result =
          '${ids.length} 区間に${dateLabel(d)}の${net.verb}を記録しました'
          '${first == 0 ? '' : '（うち初めての${net.verb} $first 区間）'}',
    );
  }

  void _update() {
    final f = _from, to = _to;
    setState(() {
      _result = null;
      _path = (f != null && to != null)
          ? widget.graph.path(widget.route, f, to)
          : const [];
    });
    widget.highlight(_path.isEmpty ? widget.route.segments : _path);
  }

  Widget _stationPicker(
    String label,
    String? value,
    void Function(String?) onSelected,
  ) => DropdownMenu<String>(
    label: Text(label),
    width: 220,
    initialSelection: value,
    enableFilter: true,
    requestFocusOnTap: true,
    menuHeight: 320,
    dropdownMenuEntries: [
      for (final s in _stations) DropdownMenuEntry(value: s, label: s),
    ],
    onSelected: (v) {
      onSelected(v);
      _update();
    },
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final store = widget.store;
    final net = _net;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final ridden = store.riddenSegments;
        final routeKm = widget.route.km;
        final routeRidden = widget.route.riddenKm(ridden);
        final pathKm = _path.fold<double>(0, (a, s) => a + s.km);
        final pathUnridden = _path
            .where((s) => !ridden.contains(s.id))
            .fold<double>(0, (a, s) => a + s.km);
        // 「乗車済み」ボタンは選んだ区間の状態を表すトグルにする（すべて乗車済みなら押された見た目）
        final allRidden =
            _path.isNotEmpty && _path.every((s) => ridden.contains(s.id));
        // 記録する乗車日を選んでいるとき、その日の乗車がまだない区間の数
        final notRecorded = _date == null
            ? 0
            : _path.where((s) => !store.hasRideOn(s.id, _date!)).length;
        final recordedAll = _path.isNotEmpty && notRecorded == 0;
        final hasHistory = _path.any((s) => store.hasManualRide(s.id));
        final canRideAll = widget.route.segments.any(
          (s) => !ridden.contains(s.id),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.route.label, style: t.headlineSmall),
              Text(
                '${widget.route.subtitle}・${net.verb} ${_km(routeRidden)} / ${_km(routeKm)}',
                style: t.bodyMedium,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _stationPicker(net.fromNode, _from, (v) => _from = v),
                  const Icon(Icons.arrow_forward),
                  _stationPicker(net.toNode, _to, (v) => _to = v),
                ],
              ),
              const SizedBox(height: 12),
              if (_from != null && _to != null)
                Text(
                  _path.isEmpty
                      ? '2つの${net.node}の間の経路が見つかりません'
                      : '${_path.length} 区間・${_km(pathKm)}'
                            '（${pathUnridden == 0 ? 'すべて${net.done}' : 'うち${net.undone} ${_km(pathUnridden)}'}）',
                  style: t.bodyMedium,
                ),
              DateField(
                label: '記録する${net.date}',
                dateName: net.date,
                value: _date,
                onChanged: (d) => setState(() {
                  _date = d;
                  _result = null;
                }),
              ),
              if (_date != null)
                Text(
                  '選んだ区間すべてに、この日の${net.verb}を記録します'
                  '（${net.done}の区間にも、この日の${net.history}を足します）',
                  style: t.bodySmall,
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // 選んだ区間すべてにその日の乗車がある: 状態の表示（押しても何も起きない）
                  if (_date case final d? when recordedAll)
                    FilledButton.icon(
                      onPressed: null,
                      style: FilledButton.styleFrom(
                        disabledBackgroundColor: Theme.of(context)
                            .colorScheme
                            .primary,
                        disabledForegroundColor: Theme.of(context)
                            .colorScheme
                            .onPrimary,
                      ),
                      icon: const Icon(Icons.check),
                      label: Text('${dateLabel(d)}に${net.done}'),
                    )
                  else if (_date case final d?)
                    OutlinedButton(
                      onPressed: _path.isEmpty
                          ? null
                          : () => _recordOn(_path, d),
                      child: Text(
                        notRecorded < _path.length
                            ? '残り $notRecorded 区間に${dateLabel(d)}の${net.verb}を記録'
                            : '${dateLabel(d)}の${net.verb}を記録',
                      ),
                    )
                  else if (allRidden) ...[
                    // 状態の表示（押しても何も起きない）。押せないボタンの灰色にせず、青地に白字で出す
                    FilledButton.icon(
                      onPressed: null,
                      style: FilledButton.styleFrom(
                        disabledBackgroundColor: Theme.of(context)
                            .colorScheme
                            .primary,
                        disabledForegroundColor: Theme.of(context)
                            .colorScheme
                            .onPrimary,
                      ),
                      icon: const Icon(Icons.check),
                      label: Text(net.done),
                    ),
                    // この画面で乗車済みにした直後は「元に戻す」を出すので、未乗に戻すは出さない
                    if (_result == null)
                      OutlinedButton(
                        onPressed: () => _apply(_path, false),
                        child: Text('${net.undone}に戻す'),
                      ),
                  ] else
                    OutlinedButton(
                      onPressed: _path.isEmpty
                          ? null
                          : () => _apply(_path, true),
                      child: Text('${net.done}にする'),
                    ),
                  // 日付を選んでいれば全線にその日の乗車を記録し、選んでいなければ未乗の区間を乗車済みにする
                  if (_date case final d?)
                    TextButton(
                      onPressed: () => _recordOn(widget.route.segments, d),
                      child: const Text('全線に記録'),
                    )
                  else
                    TextButton(
                      onPressed: canRideAll
                          ? () => _apply(widget.route.segments, true)
                          : null,
                      child: Text('全線を${net.done}にする'),
                    ),
                  if (hasHistory)
                    TextButton(
                      onPressed: () => _deleteHistory(_path),
                      child: Text('${net.history}を消す'),
                    ),
                  // 元に戻すは、この画面で操作した直後だけ出す（駅を選び直すと消える）
                  if (store.canUndo && _result != null)
                    TextButton.icon(
                      onPressed: () async {
                        await store.undo();
                        setState(() => _result = null);
                      },
                      icon: const Icon(Icons.undo),
                      label: const Text('元に戻す'),
                    ),
                ],
              ),
              if (_result case final r?) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(child: Text(r, style: t.bodyMedium)),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// 地図の記録を消して未乗に戻すか確かめる（日付付きの記録 [dated] 件も消えるため）。閉じたら null
Future<bool?> confirmUnride(BuildContext context, Network net, int dated) =>
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${net.undone}に戻しますか？'),
        content: Text('日付の付いた${net.history} $dated 件も消えます。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('${net.undone}に戻す'),
          ),
        ],
      ),
    );

/// 乗車・走行の履歴の編集の結果
class _RideEdit {
  const _RideEdit(this.date, this.memo, {this.delete = false});

  final DateTime? date;
  final String memo;
  final bool delete;
}

/// 乗車・走行の履歴を足す・直すダイアログ。直すときは消すこともできる
class _RideDialog extends StatefulWidget {
  const _RideDialog({
    required this.ride,
    required this.network,
    required this.exists,
  });

  /// 直す記録（足すときは null）
  final RideEntry? ride;
  final Network network;

  /// その日の乗車がもう記録されているか
  final bool Function(DateTime d) exists;

  @override
  State<_RideDialog> createState() => _RideDialogState();
}

class _RideDialogState extends State<_RideDialog> {
  late DateTime? _date = widget.ride?.date;
  late final _memo = TextEditingController(text: widget.ride?.memo ?? '');

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final net = widget.network;
    final editing = widget.ride != null;
    final d = _date;
    final duplicate = d != null && widget.exists(d);
    return AlertDialog(
      title: Text(editing ? '${net.verb}の記録を直す' : '${net.verb}の記録を追加'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DateField(
              label: net.date,
              dateName: net.date,
              value: _date,
              onChanged: (d) => setState(() => _date = d),
            ),
            // 日付のない記録は何も残らないので作らない
            if (d == null)
              Text(
                '${net.date}を選んでください',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (duplicate)
              Text(
                'この日の${net.verb}はもう記録されています',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            TextField(
              controller: _memo,
              maxLines: 3,
              maxLength: RecordsStore.maxMemoLength,
              decoration: const InputDecoration(labelText: 'メモ'),
            ),
          ],
        ),
      ),
      actions: [
        if (editing)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _RideEdit(null, '', delete: true)),
            child: const Text('消す'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: d == null || duplicate
              ? null
              : () => Navigator.pop(context, _RideEdit(d, _memo.text)),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// 日付を選ぶダイアログ（まとめて消す日付を選ぶ）。選んだ日付を返す。閉じたら null
class _PickDatesDialog extends StatefulWidget {
  const _PickDatesDialog({
    required this.title,
    required this.dates,
    required this.counts,
  });

  final String title;

  /// 日付（null は日付なし）
  final List<DateTime?> dates;

  /// 日付ごとの記録の件数
  final Map<DateTime?, int> counts;

  @override
  State<_PickDatesDialog> createState() => _PickDatesDialogState();
}

class _PickDatesDialogState extends State<_PickDatesDialog> {
  final Set<DateTime?> _picked = {};

  @override
  Widget build(BuildContext context) {
    final all = _picked.length == widget.dates.length;
    final n = _picked.fold<int>(0, (a, d) => a + widget.counts[d]!);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('すべて選ぶ'),
              value: all,
              onChanged: (v) => setState(() {
                _picked.clear();
                if (v == true) _picked.addAll(widget.dates);
              }),
            ),
            const Divider(height: 1),
            for (final d in widget.dates)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(d == null ? '日付なし' : dateLabel(d)),
                subtitle: Text('${widget.counts[d]} 件'),
                value: _picked.contains(d),
                onChanged: (v) => setState(
                  () => v == true ? _picked.add(d) : _picked.remove(d),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: _picked.isEmpty
              ? null
              : () => Navigator.pop(context, Set.of(_picked)),
          child: Text(n == 0 ? '消す' : '$n 件を消す'),
        ),
      ],
    );
  }
}
