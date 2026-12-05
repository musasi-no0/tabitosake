import 'package:material_ui/material_ui.dart';

import '../data/areas.dart';
import '../data/records.dart';
import 'status_filter.dart';
import '../widgets/search_field.dart';

/// 都市圏の一覧。名前で検索し、都道府県・踏破状況・分類で絞り込む（S-2-3）。
/// 都市圏を選ぶと、その都市圏を返して閉じる。
class AreaListScreen extends StatefulWidget {
  const AreaListScreen({super.key, required this.index, required this.store});

  final AreaIndex index;
  final RecordsStore store;

  @override
  State<AreaListScreen> createState() => _AreaListScreenState();
}

class _AreaListScreenState extends State<AreaListScreen> {
  String _query = '';
  String? _pref;
  bool? _metropolitan;
  final Set<StatusFilter> _status = {};

  StatusFilter _statusOf(AreaInfo a) => StatusFilter.of(widget.store, a.id);

  @override
  Widget build(BuildContext context) {
    final q = _query.trim();
    final areas = widget.index.areas.where((a) {
      if (q.isNotEmpty && !a.matches(q)) return false;
      if (_pref != null && !a.prefs.contains(_pref)) return false;
      if (_metropolitan != null && a.isMetropolitan != _metropolitan) {
        return false;
      }
      if (_status.isNotEmpty && !_status.contains(_statusOf(a))) return false;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('都市圏一覧（${areas.length} / ${widget.index.areas.length}）'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              children: [
                SearchField(
                  hint: '都市圏名・中心都市名で検索',
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      DropdownMenu<String?>(
                        label: const Text('都道府県'),
                        width: 160,
                        initialSelection: _pref,
                        menuHeight: 400,
                        dropdownMenuEntries: [
                          const DropdownMenuEntry(value: null, label: 'すべて'),
                          for (final (i, name) in prefectureNames.indexed)
                            DropdownMenuEntry(
                              value: (i + 1).toString().padLeft(2, '0'),
                              label: name,
                            ),
                        ],
                        onSelected: (v) => setState(() => _pref = v),
                      ),
                      const SizedBox(width: 12),
                      SegmentedButton<bool?>(
                        segments: const [
                          ButtonSegment(value: null, label: Text('すべて')),
                          ButtonSegment(value: true, label: Text('大都市')),
                          ButtonSegment(value: false, label: Text('小都市')),
                        ],
                        selected: {_metropolitan},
                        onSelectionChanged: (v) =>
                            setState(() => _metropolitan = v.first),
                      ),
                      const SizedBox(width: 12),
                      StatusFilterChips(
                        selected: _status,
                        onChanged: (f, v) => setState(
                          () => v ? _status.add(f) : _status.remove(f),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: areas.length,
              itemBuilder: (context, i) {
                final a = areas[i];
                final rec = widget.store.area(a.id);
                final f = _statusOf(a);
                return ListTile(
                  leading: CircleAvatar(backgroundColor: f.color, radius: 10),
                  title: Text(a.displayName),
                  subtitle: Text(
                    '${prefectureName(a.pref)}・${a.classLabel}・${f.label(prefecture: false)}'
                    '${rec.memo.isEmpty ? '' : '・${rec.memo}'}',
                  ),
                  onTap: () => Navigator.pop(context, a),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
