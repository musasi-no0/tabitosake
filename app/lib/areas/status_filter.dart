import 'package:material_ui/material_ui.dart';

import '../data/records.dart';
import '../data/visit_status.dart';

/// 一覧の絞り込みに使う「踏破状況」。未踏を含めるため VisitStatus とは別に持つ
enum StatusFilter {
  unvisited,
  passed,
  alighted,
  walked,
  stayed,
  lived;

  /// 地域の記録の一番上の段階（なければ未踏）
  static StatusFilter of(RecordsStore store, String id) {
    final top = store.area(id).top;
    return top == null ? unvisited : values[top.index + 1];
  }

  String label({required bool prefecture}) => this == unvisited
      ? VisitStatus.unvisitedLabel
      : VisitStatus.values[index - 1].labelFor(prefecture: prefecture);

  Color get color => this == unvisited
      ? VisitStatus.unvisitedColor
      : VisitStatus.values[index - 1].color;
}

/// 踏破状況の絞り込みのチップ（上の段階から並べる）
class StatusFilterChips extends StatelessWidget {
  const StatusFilterChips({
    super.key,
    required this.selected,
    required this.onChanged,
    this.prefecture = false,
  });

  final Set<StatusFilter> selected;

  /// 都道府県の一覧なら true（段階の表示名が違う）
  final bool prefecture;
  final void Function(StatusFilter f, bool on) onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final f in StatusFilter.values.reversed)
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: FilterChip(
            avatar: CircleAvatar(backgroundColor: f.color, radius: 6),
            label: Text(f.label(prefecture: prefecture)),
            selected: selected.contains(f),
            onSelected: (v) => onChanged(f, v),
          ),
        ),
    ],
  );
}
