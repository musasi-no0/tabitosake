import 'package:material_ui/material_ui.dart';

import '../data/line_graph.dart';
import '../data/records.dart';

/// 地図上で区間を強調表示し、その範囲に地図を合わせる処理（MapScreen が渡す）
typedef HighlightSegments = Future<void> Function(List<LineSegment> segments);

String _km(double v) => '${v.toStringAsFixed(1)} km';

/// 乗車日・走行日の表示（例: 2025年8月1日）
String rideDateLabel(DateTime d) => '${d.year}年${d.month}月${d.day}日';

/// 乗車日・走行日を選ぶ（今日より後は選べない）。選ばずに閉じたら null
Future<DateTime?> pickRideDate(
  BuildContext context,
  DateTime? initial, {
  String helpText = '乗車日',
}) {
  final today = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: initial ?? today,
    firstDate: DateTime(1900),
    lastDate: today,
    helpText: helpText,
  );
}

/// 乗車日・走行日の欄（なし／日付）。押すと日付を選び、バツで消す
class RideDateField extends StatelessWidget {
  const RideDateField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = '乗車日',
    this.dateName = '乗車日',
  });

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final String label;

  /// 日付の呼び名（乗車日・走行日）。日付を選ぶ画面と消すボタンに出す
  final String dateName;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: const Icon(Icons.event),
      title: Text('$label: ${v == null ? 'なし' : rideDateLabel(v)}'),
      onTap: () async {
        final d = await pickRideDate(context, v, helpText: dateName);
        if (d != null) onChanged(d);
      },
      trailing: v == null
          ? const Icon(Icons.edit_calendar)
          : IconButton(
              tooltip: '$dateNameを消す',
              icon: const Icon(Icons.close),
              onPressed: () => onChanged(null),
            ),
    );
  }
}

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
                  RideDateField(
                    label: net.date,
                    dateName: net.date,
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
                // 「乗車済み」（走行済み）はスイッチの説明なので、スイッチのすぐ左に置く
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
                        onChanged: (v) {
                          setState(() => _result = null);
                          store.setRidden([segment.id], v, on: _segmentDate);
                        },
                      ),
                    ],
                  ),
                ),
                // 日付の欄は常に出す。乗車済みなら区間の乗車日を変え、未乗なら乗車済みにするときに付ける
                if (ridden.contains(segment.id))
                  RideDateField(
                    label: net.date,
                    dateName: net.date,
                    value: store.rideDate(segment.id),
                    onChanged: (d) => store.setRideDate([segment.id], d),
                  )
                else
                  RideDateField(
                    label: '${net.done}にするときの${net.date}',
                    dateName: net.date,
                    value: _segmentDate,
                    onChanged: (d) => setState(() => _segmentDate = d),
                  ),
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

  /// 乗車済みにするときに一緒に付ける乗車日
  DateTime? _date;

  /// 直前の操作の結果（例: 3 区間（12.3 km）を乗車済みにしました）。駅を選び直すと消す
  String? _result;

  @override
  void initState() {
    super.initState();
    widget.highlight(widget.route.segments);
  }

  /// 区間を乗車済みにする（[ridden] が false なら未乗に戻す）。変わった区間の数と距離を結果に出す
  Future<void> _apply(List<LineSegment> segs, bool ridden) async {
    final net = _net;
    final store = widget.store;
    final changed = segs
        .where(
          (s) => ridden
              ? !store.isRidden(s.id) ||
                    (_date != null && store.rideDate(s.id) == null)
              : store.isRidden(s.id),
        )
        .toList();
    // 乗車済みの区間に乗車日だけを付けたのか
    final dateOnly = ridden && changed.every((s) => store.isRidden(s.id));
    await store.setRidden(segs.map((s) => s.id), ridden, on: _date);
    final km = changed.fold<double>(0, (a, s) => a + s.km);
    setState(
      () => _result = dateOnly
          ? '${changed.length} 区間に${net.date}を付けました'
          : '${changed.length} 区間（${_km(km)}）を${ridden ? '${net.done}にしました' : '${net.undone}に戻しました'}',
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
        // すべて乗車済みでも、乗車日を選んでいて乗車日のない区間があれば、乗車日だけを付けられる
        final canAddDate =
            allRidden &&
            _date != null &&
            _path.any((s) => store.rideDate(s.id) == null);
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
              RideDateField(
                label: '${net.done}にするときの${net.date}',
                dateName: net.date,
                value: _date,
                onChanged: (d) => setState(() => _date = d),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (allRidden) ...[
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
                  if (canAddDate)
                    TextButton(
                      onPressed: () => _apply(_path, true),
                      child: Text('${net.date}だけ付ける'),
                    ),
                  TextButton(
                    onPressed: canRideAll
                        ? () => _apply(widget.route.segments, true)
                        : null,
                    child: Text('全線を${net.done}にする'),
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
