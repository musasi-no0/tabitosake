import 'package:material_ui/material_ui.dart';

import '../data/rail_graph.dart';
import '../data/records.dart';

/// 地図上で区間を強調表示し、その範囲に地図を合わせる処理（MapScreen が渡す）
typedef HighlightSegments = Future<void> Function(List<RailSegment> segments);

String _km(double v) => '${v.toStringAsFixed(1)} km';

/// 範囲の表示名（「A ～ B」、支線があれば添える）
String _runLabel(RailRun run, RailRoute route) {
  if (route.isClosed && run.ends.every((e) => e.isEmpty)) return '廃線区間';
  String name(String n) => n.isEmpty ? '（分岐）' : n;
  final e = run.ends;
  final main = '${name(e[0])} ～ ${name(e.length > 1 ? e[1] : e[0])}';
  return e.length > 2
      ? '$main（支線 ${e.sublist(2).map(name).join('・')} 方面を含む）'
      : main;
}

/// タップした路線の乗車状況（S-4-2）。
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
  final RailSegment segment;
  final RailGraph graph;
  final RecordsStore store;
  final HighlightSegments highlight;

  /// 「この路線で区間を指定」が押されたとき
  final void Function(RailRoute route) onPickRange;

  @override
  State<SegmentSheet> createState() => _SegmentSheetState();
}

class _SegmentSheetState extends State<SegmentSheet> {
  /// true: タップした区間を含む未乗の範囲だけを強調する / false: 路線全体
  bool _unriddenOnly = false;

  RailRoute get _route => widget.segment.route;

  /// タップした区間を含む未乗の範囲（タップした区間が乗車済みなら null）
  RailRun? _unriddenRun(Set<String> ridden) {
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

    Widget runList(String title, List<RailRun> runs) => Column(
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
                  '${route.operator}・乗車 ${_km(done)} / ${_km(route.km)}'
                  '（${route.km == 0 ? '-' : (done * 100 / route.km).toStringAsFixed(1)}%）',
                  style: t.bodyMedium,
                ),
                if (run != null && !route.isClosed) ...[
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('路線全体')),
                      ButtonSegment(value: true, label: Text('この未乗区間だけ')),
                    ],
                    selected: {_unriddenOnly},
                    showSelectedIcon: false,
                    onSelectionChanged: (v) => _setFocus(v.first),
                  ),
                ],
                if (_unriddenOnly && run != null) ...[
                  const SizedBox(height: 12),
                  Text('未乗区間', style: t.titleSmall),
                  Row(
                    children: [
                      Expanded(child: Text(_runLabel(run, route))),
                      Text(_km(run.km), style: t.bodySmall),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () =>
                        store.setRidden(run.segments.map((s) => s.id), true),
                    icon: const Icon(Icons.check),
                    label: const Text('この未乗区間を乗車済みにする'),
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  runList('乗車済み', graph.runs(route, ridden)),
                  const SizedBox(height: 8),
                  runList('未乗', graph.runs(route, unridden)),
                ],
                const Divider(height: 24),
                Text('タップした区間', style: t.titleSmall),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    !graph.hasStationNames(segment)
                        ? '廃線区間・${_km(segment.km)}'
                        : '${nodeName(segment.from)} ― ${nodeName(segment.to)}・${_km(segment.km)}',
                  ),
                  subtitle: const Text('乗車済み'),
                  value: ridden.contains(segment.id),
                  onChanged: (v) => store.setRidden([segment.id], v),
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
                        onPressed: store.undo,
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

/// 駅を2つ指定して、間の区間をまとめて記録する（S-4-3）
class RangeSheet extends StatefulWidget {
  const RangeSheet({
    super.key,
    required this.route,
    required this.graph,
    required this.store,
    required this.highlight,
  });

  final RailRoute route;
  final RailGraph graph;
  final RecordsStore store;
  final HighlightSegments highlight;

  @override
  State<RangeSheet> createState() => _RangeSheetState();
}

class _RangeSheetState extends State<RangeSheet> {
  late final List<String> _stations = widget.graph.stationsOf(widget.route);
  String? _from;
  String? _to;
  List<RailSegment> _path = const [];

  @override
  void initState() {
    super.initState();
    widget.highlight(widget.route.segments);
  }

  void _update() {
    final f = _from, to = _to;
    setState(() {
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
                '${widget.route.operator}・乗車 ${_km(routeRidden)} / ${_km(routeKm)}',
                style: t.bodyMedium,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _stationPicker('乗車駅', _from, (v) => _from = v),
                  const Icon(Icons.arrow_forward),
                  _stationPicker('降車駅', _to, (v) => _to = v),
                ],
              ),
              const SizedBox(height: 12),
              if (_from != null && _to != null)
                Text(
                  _path.isEmpty
                      ? '2駅の間の経路が見つかりません'
                      : '${_path.length} 区間・${_km(pathKm)}（うち未乗 ${_km(pathUnridden)}）',
                  style: t.bodyMedium,
                ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _path.isEmpty
                        ? null
                        : () => store.setRidden(_path.map((s) => s.id), true),
                    icon: const Icon(Icons.check),
                    label: const Text('乗車済みにする'),
                  ),
                  OutlinedButton(
                    onPressed: _path.isEmpty
                        ? null
                        : () => store.setRidden(_path.map((s) => s.id), false),
                    child: const Text('未乗に戻す'),
                  ),
                  TextButton(
                    onPressed: () => store.setRidden(
                      widget.route.segments.map((s) => s.id),
                      true,
                    ),
                    child: const Text('全線を乗車済みにする'),
                  ),
                  if (store.canUndo)
                    TextButton.icon(
                      onPressed: store.undo,
                      icon: const Icon(Icons.undo),
                      label: const Text('元に戻す'),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
