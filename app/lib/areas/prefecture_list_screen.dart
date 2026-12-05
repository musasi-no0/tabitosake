import 'package:material_ui/material_ui.dart';

import '../data/areas.dart';
import '../data/records.dart';
import '../data/visit_status.dart';
import 'status_filter.dart';
import '../widgets/search_field.dart';

/// 都道府県の一覧。地方ごとに並べ、名前と踏破状況で絞り込む。
/// 都道府県を選ぶと、その都道府県を返して閉じる。
/// 「選択」モードでは、選んだ都道府県の段階をまとめて付け外しできる。
class PrefectureListScreen extends StatefulWidget {
  const PrefectureListScreen({
    super.key,
    required this.index,
    required this.store,
  });

  final PrefectureIndex index;
  final RecordsStore store;

  @override
  State<PrefectureListScreen> createState() => _PrefectureListScreenState();
}

class _PrefectureListScreenState extends State<PrefectureListScreen> {
  String _query = '';
  final Set<StatusFilter> _status = {};

  /// 選択モードなら選んだ都道府県の ID（選択モードでなければ null）
  Set<String>? _selected;

  RecordsStore get _store => widget.store;

  List<PrefectureInfo> _visible() {
    final q = _query.trim();
    return widget.index.prefectures.where((p) {
      if (q.isNotEmpty && !p.matches(q)) return false;
      if (_status.isNotEmpty &&
          !_status.contains(StatusFilter.of(_store, p.id))) {
        return false;
      }
      return true;
    }).toList();
  }

  /// この画面だけの通知（画面を閉じたら一緒に消える）
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  /// 次の操作をしたら「元に戻す」の通知を消す（押し間違いを防ぐ）
  void _act(VoidCallback f) {
    _messenger.currentState?.hideCurrentSnackBar();
    setState(f);
  }

  /// 選んだ都道府県の段階をまとめて変える
  Future<void> _bulkEdit() async {
    final ids = _selected!;
    // 未踏に戻すときは null を返すので、選ばずに閉じたときと区別する
    final choice = await showDialog<(VisitStatus?,)>(
      context: context,
      builder: (context) {
        Widget option(VisitStatus? s) => SimpleDialogOption(
          onPressed: () => Navigator.pop(context, (s,)),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: s?.color ?? VisitStatus.unvisitedColor,
                radius: 8,
              ),
              const SizedBox(width: 12),
              Text(s?.labelFor(prefecture: true) ?? VisitStatus.unvisitedLabel),
            ],
          ),
        );
        return SimpleDialog(
          title: Text('${ids.length} 都道府県の段階'),
          children: [
            for (final s in VisitStatus.values.reversed) option(s),
            option(null),
          ],
        );
      },
    );
    if (choice == null || !mounted) return;
    final (s,) = choice;
    final n = await _store.setStatusMany(ids, s);
    if (!mounted) return;
    setState(() => _selected = null);
    final label = s?.labelFor(prefecture: true) ?? VisitStatus.unvisitedLabel;
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(n == 0 ? '変わった都道府県はありません' : '$n 都道府県を「$label」にしました'),
          // 操作ボタンがあっても数秒で消す（残り続けると押し間違えやすい）
          persist: false,
          duration: const Duration(seconds: 4),
          action: n == 0
              ? null
              : SnackBarAction(
                  label: '元に戻す',
                  onPressed: () async {
                    await _store.undo();
                    if (mounted) setState(() {});
                  },
                ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.index.prefectures;
    final prefs = _visible();
    final selected = _selected;

    final items = <Widget>[];
    for (final region in regionNames) {
      final inRegion = prefs.where((p) => p.region == region).toList();
      if (inRegion.isEmpty) continue;
      items.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(region, style: Theme.of(context).textTheme.titleSmall),
        ),
      );
      for (final p in inRegion) {
        final rec = _store.area(p.id);
        final f = StatusFilter.of(_store, p.id);
        final status = CircleAvatar(backgroundColor: f.color, radius: 10);
        final subtitle = Text(
          '${f.label(prefecture: true)}${rec.memo.isEmpty ? '' : '・${rec.memo}'}',
        );
        items.add(
          selected == null
              ? ListTile(
                  leading: status,
                  title: Text(p.name),
                  subtitle: subtitle,
                  onTap: () {
                    _messenger.currentState?.hideCurrentSnackBar();
                    Navigator.pop(context, p);
                  },
                )
              : CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  secondary: status,
                  title: Text(p.name),
                  subtitle: subtitle,
                  value: selected.contains(p.id),
                  onChanged: (v) => _act(
                    () => v! ? selected.add(p.id) : selected.remove(p.id),
                  ),
                ),
        );
      }
    }

    return ScaffoldMessenger(
      key: _messenger,
      child: Scaffold(
        appBar: selected == null
            ? AppBar(
                title: Text('都道府県一覧（${prefs.length} / ${all.length}）'),
                actions: [
                  IconButton(
                    tooltip: 'まとめて変更',
                    icon: const Icon(Icons.checklist),
                    // 選択モードでは段階の絞り込みを解除して隠す（押すと段階が付くように見えるため）
                    onPressed: () => _act(() {
                      _selected = {};
                      _status.clear();
                    }),
                  ),
                ],
              )
            : AppBar(
                leading: IconButton(
                  tooltip: '選択をやめる',
                  icon: const Icon(Icons.close),
                  onPressed: () => _act(() => _selected = null),
                ),
                title: Text('${selected.length} 件を選択'),
                actions: [
                  // 表示している（絞り込んだ）都道府県が対象
                  TextButton(
                    onPressed: () => _act(() {
                      final ids = prefs.map((p) => p.id);
                      selected.containsAll(ids)
                          ? selected.removeAll(ids)
                          : selected.addAll(ids);
                    }),
                    child: Text(
                      selected.containsAll(prefs.map((p) => p.id))
                          ? '選択を解除'
                          : 'すべて選択',
                    ),
                  ),
                ],
              ),
        bottomNavigationBar: selected == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: FilledButton.icon(
                    onPressed: selected.isEmpty ? null : _bulkEdit,
                    icon: const Icon(Icons.edit),
                    label: const Text('段階を変える'),
                  ),
                ),
              ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                children: [
                  SearchField(
                    hint: '都道府県名で検索',
                    onChanged: (v) => _act(() => _query = v),
                  ),
                  if (selected == null) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: StatusFilterChips(
                        prefecture: true,
                        selected: _status,
                        onChanged: (f, v) =>
                            _act(() => v ? _status.add(f) : _status.remove(f)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: ListView(children: items)),
          ],
        ),
      ),
    );
  }
}
