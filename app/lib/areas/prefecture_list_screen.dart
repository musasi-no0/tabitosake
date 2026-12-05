import 'package:material_ui/material_ui.dart';

import '../data/areas.dart';
import '../data/records.dart';
import 'region_selection.dart';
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

class _PrefectureListScreenState extends State<PrefectureListScreen>
    with RegionSelection {
  String _query = '';
  final Set<StatusFilter> _status = {};

  @override
  RecordsStore get store => widget.store;
  @override
  String get unitName => '都道府県';
  @override
  bool get prefecture => true;

  List<PrefectureInfo> _visible() {
    final q = _query.trim();
    return widget.index.prefectures.where((p) {
      if (q.isNotEmpty && !p.matches(q)) return false;
      if (_status.isNotEmpty &&
          !_status.contains(StatusFilter.of(store, p.id))) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.index.prefectures;
    final prefs = _visible();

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
        final rec = store.area(p.id);
        final f = StatusFilter.of(store, p.id);
        items.add(
          regionTile(
            id: p.id,
            leading: CircleAvatar(backgroundColor: f.color, radius: 10),
            title: Text(p.name),
            subtitle: Text(
              '${f.label(prefecture: true)}${rec.memo.isEmpty ? '' : '・${rec.memo}'}',
            ),
            onTap: () => Navigator.pop(context, p),
          ),
        );
      }
    }

    return ScaffoldMessenger(
      key: messengerKey,
      child: Scaffold(
        appBar: selected == null
            ? AppBar(
                title: Text('都道府県一覧（${prefs.length} / ${all.length}）'),
                actions: [selectModeButton(_status.clear)],
              )
            : selectionAppBar(prefs.map((p) => p.id)),
        bottomNavigationBar: bulkEditBar(),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                children: [
                  SearchField(
                    hint: '都道府県名で検索',
                    onChanged: (v) => act(() => _query = v),
                  ),
                  if (selected == null) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: StatusFilterChips(
                        prefecture: true,
                        selected: _status,
                        onChanged: (f, v) =>
                            act(() => v ? _status.add(f) : _status.remove(f)),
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
