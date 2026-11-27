import 'package:material_ui/material_ui.dart';

import '../data/rail_graph.dart';
import '../data/records.dart';

/// 路線の一覧。事業者名・路線名で探し、乗車済みの割合を見る（S-4-4）。
/// 路線を選ぶと、その路線を返して閉じる。
class RouteListScreen extends StatefulWidget {
  const RouteListScreen({super.key, required this.graph, required this.store});

  final RailGraph graph;
  final RecordsStore store;

  @override
  State<RouteListScreen> createState() => _RouteListScreenState();
}

class _RouteListScreenState extends State<RouteListScreen> {
  String _query = '';
  bool _incompleteOnly = false;
  bool _includeClosed = false;

  @override
  Widget build(BuildContext context) {
    final ridden = widget.store.riddenSegments;
    final q = _query.trim();
    final routes = widget.graph.routes.where((r) {
      if (r.isClosed && !_includeClosed) return false;
      if (q.isNotEmpty && !r.line.contains(q) && !r.operator.contains(q)) {
        return false;
      }
      if (_incompleteOnly && r.isComplete(ridden)) return false;
      return true;
    }).toList()..sort((a, b) => a.compareTo(b));
    final total = routes.fold<double>(0, (a, r) => a + r.km);
    final done = routes.fold<double>(0, (a, r) => a + r.riddenKm(ridden));

    return Scaffold(
      appBar: AppBar(
        title: const Text('路線一覧'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(108),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '路線名・事業者名で検索',
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilterChip(
                      label: const Text('未完乗のみ'),
                      selected: _incompleteOnly,
                      onSelected: (v) => setState(() => _incompleteOnly = v),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('廃線を含む'),
                      selected: _includeClosed,
                      onSelected: (v) => setState(() => _includeClosed = v),
                    ),
                    const Spacer(),
                    Text(
                      '${routes.length} 路線・${done.toStringAsFixed(0)} / ${total.toStringAsFixed(0)} km',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      body: ListView.builder(
        itemCount: routes.length,
        itemBuilder: (context, i) {
          final r = routes[i];
          final km = r.km;
          final rk = r.riddenKm(ridden);
          return ListTile(
            title: Text(r.label),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${r.operator}（${r.isClosed ? '廃線' : r.operatorType}）・'
                  '${rk.toStringAsFixed(1)} / ${km.toStringAsFixed(1)} km'
                  '（${km == 0 ? '-' : (rk * 100 / km).toStringAsFixed(1)}%）',
                ),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: km == 0 ? 0 : (rk / km).clamp(0, 1),
                ),
              ],
            ),
            onTap: () => Navigator.pop(context, r),
          );
        },
      ),
    );
  }
}
