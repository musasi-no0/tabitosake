import 'package:material_ui/material_ui.dart';

import '../data/areas.dart';
import '../data/records.dart';
import '../data/visit_status.dart';
import '../widgets/date_field.dart';

/// 地域（都道府県・都市圏）の詳細と踏破記録の編集。
///
/// 訪問は1回ごとの記録（S-3-4）で持ち、地図の色（段階）は記録のうち一番上の段階（都道府県は都市圏から
/// 来る段階も合わせる）。段階のボタンは日付のない地図の記録の段階を変え、その下の欄は「その段階になった日」
/// （記録がまだなければ記録するときの訪問日）。鉄道・高速道路のスイッチと日付の欄と同じ流れ。
/// 日付のない記録以外の記録や都市圏から来る段階より下のボタンは押せない（docs/visit-history-design.md）。
class RegionSheet extends StatefulWidget {
  const RegionSheet({
    super.key,
    required this.region,
    required this.store,
    required this.areas,
    required this.prefectures,
  });

  final Region region;
  final RecordsStore store;

  /// 都市圏・都道府県の名前を引くため
  final AreaIndex areas;
  final PrefectureIndex prefectures;

  @override
  State<RegionSheet> createState() => _RegionSheetState();
}

class _RegionSheetState extends State<RegionSheet> {
  /// 直前の操作の結果（履歴に記録した、都市圏の記録に合わせて都道府県の段階が変わった、など）
  String? _result;

  /// 地図で付けた記録がないとき、段階を押して記録するときに一緒に付ける訪問日
  DateTime? _date;

  /// テスト用: 訪問日を選んだ状態にする
  @visibleForTesting
  void setDateForTest(DateTime d) => setState(() => _date = d);

  RecordsStore get _store => widget.store;
  String get _id => widget.region.id;
  bool get _prefecture => widget.region is PrefectureInfo;

  String _label(VisitStatus? s, {bool? prefecture}) =>
      s?.labelFor(prefecture: prefecture ?? _prefecture) ??
      VisitStatus.unvisitedLabel;

  /// 記録を変える操作を行い、結果を出す。[done] は操作そのものの結果。
  /// 都市圏の操作で中心都市の都道府県の段階が変わったら、そのことも出す
  Future<void> _run(Future<void> Function() action, {String? done}) async {
    final region = widget.region;
    final prefId = region is AreaInfo
        ? '${PrefectureInfo.idPrefix}:${region.pref}'
        : null;
    final before = prefId == null ? null : _store.status(prefId);
    await action();
    if (!mounted) return;
    final after = prefId == null ? null : _store.status(prefId);
    setState(() {
      final name = widget.prefectures.byId[prefId]?.name ?? '';
      final label = _label(after, prefecture: true);
      // 上がったときは「も〜になりました」、下がったとき（元に戻す・履歴を消すなど）は「は〜に戻りました」
      final pref = prefId == null || before == after
          ? null
          : (after?.index ?? -1) > (before?.index ?? -1)
          ? '都市圏の記録に合わせて、$nameも「$label」になりました'
          : '都市圏の記録に合わせて、$nameは「$label」に戻りました';
      final lines = [?done, ?pref];
      _result = lines.isEmpty ? null : lines.join('\n');
    });
  }

  /// 下限の理由（例: 2026年8月1日の記録・盛岡都市圏の記録）
  String _floorReason(StatusFloor f) => [
    ...f.visits.map(
      (v) => v.date == null ? '日付なしの記録' : '${dateLabel(v.date!)}の記録',
    ),
    ...f.childAreas.map(
      (id) => '${widget.areas.byId[id]?.displayName ?? id}の記録',
    ),
  ].take(3).join('・');

  Future<void> _editMemo() async {
    final controller = TextEditingController(text: _store.memo(_id));
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('メモ'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          maxLength: RecordsStore.maxMemoLength,
          decoration: const InputDecoration(hintText: '例: 要再訪'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result != null) await _store.setMemo(_id, result);
  }

  /// 訪問の記録を足す・直す・消す（地図の記録だけ。旅行の記録は旅行の画面で変える）
  Future<void> _editVisit(VisitEntry? visit) async {
    final result = await showDialog<_VisitEdit>(
      context: context,
      builder: (_) => _VisitDialog(
        visit: visit,
        prefecture: _prefecture,
        // 同じ段階・同じ日の地図の記録をもう1つ作らない（直している記録自身は除く）
        exists: (s, d) =>
            !(visit?.status == s && visit?.date == d) &&
            _store.hasVisitOn(_id, s, d),
      ),
    );
    if (result == null || !mounted) return;
    await _run(() async {
      if (result.delete) {
        await _store.deleteVisit(visit!.id);
      } else if (visit == null) {
        await _store.addVisit(
          _id,
          result.status,
          date: result.date,
          memo: result.memo,
        );
      } else {
        await _store.updateVisit(
          VisitEntry(
            id: visit.id,
            areaId: _id,
            status: result.status,
            date: result.date,
            memo: result.memo,
          ),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final region = widget.region;
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final status = _store.status(_id);
        final floor = _store.floorOf(_id);
        final visits = _store.visitsOf(_id);
        final reached = _store.reachedVisit(_id);
        final memo = _store.memo(_id);
        bool belowFloor(VisitStatus? s) =>
            floor.status != null && (s?.index ?? -1) < floor.status!.index;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(region.displayName, style: t.headlineSmall),
                const SizedBox(height: 4),
                Text(region.summary, style: t.bodyMedium),
                if (region.detail case final detail?)
                  Text(detail, style: t.bodySmall),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // 選んでいる段階（青地）は地図の色。押すと日付のない地図の記録の段階を変え、
                    // 選んでいる段階をもう一度押すとその記録を消す（未踏か、下限があれば下限に戻る）。
                    // ほかの記録や都市圏から来る段階より下には下げられないので押せない
                    for (final s in VisitStatus.values)
                      ChoiceChip(
                        label: Text(s.labelFor(prefecture: _prefecture)),
                        selected: status == s,
                        selectedColor: s.color.withValues(alpha: 0.35),
                        // 選んでいる段階が下限そのものなら、押しても変わらないので押せない
                        onSelected:
                            belowFloor(s) || (status == s && floor.status == s)
                            ? null
                            : (_) => _run(
                                () => _store.setStatus(
                                  _id,
                                  status == s ? null : s,
                                  // 記録がまだなければ、選んでおいた訪問日で記録する
                                  date: visits.isEmpty ? _date : null,
                                ),
                              ),
                      ),
                  ],
                ),
                // 記録があれば「その段階になった日」（元になる記録の日付を直す）、
                // なければ記録するときの訪問日を選んでおく
                if (reached != null)
                  DateField(
                    label: '${_label(reached.status)}になった日',
                    dateName: '訪問日',
                    value: reached.date,
                    // 記録から計算して出す日付なので、直すだけ（記録を消すのは下の一覧から）
                    clearable: false,
                    onChanged: (d) => _run(() => _store.setReachedDate(_id, d)),
                  )
                else
                  DateField(
                    label: '記録するときの訪問日',
                    dateName: '訪問日',
                    value: _date,
                    onChanged: (d) => setState(() {
                      _date = d;
                      _result = null;
                    }),
                  ),
                if (floor.status case final f?)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '「${_label(f)}」より下にはできません'
                      '（${_floorReason(floor)}があるため）',
                      style: t.bodySmall,
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('地図の色: ${_label(status)}', style: t.bodySmall),
                    const Spacer(),
                    if (_store.canUndo)
                      TextButton.icon(
                        onPressed: () => _run(_store.undo),
                        icon: const Icon(Icons.undo),
                        label: const Text('元に戻す'),
                      ),
                  ],
                ),
                if (_result case final r?)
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
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notes),
                  title: Text(memo.isEmpty ? 'メモなし' : memo),
                  trailing: const Icon(Icons.edit),
                  onTap: _editMemo,
                ),
                const Divider(),
                Row(
                  children: [
                    Text('訪問の記録', style: t.titleSmall),
                    const Spacer(),
                    OutlinedButton.icon(
                      onPressed: () => _editVisit(null),
                      icon: const Icon(Icons.add),
                      label: const Text('記録を追加'),
                    ),
                  ],
                ),
                if (visits.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('なし', style: t.bodyMedium),
                  ),
                // 地図の記録も旅行の記録も、日付の新しい順に並べる（旅行の記録は旅行の画面で変える）
                for (final v in visits)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: CircleAvatar(
                      backgroundColor: v.status.color,
                      radius: 8,
                    ),
                    title: Text(
                      '${v.date == null ? '日付なし' : dateLabel(v.date!)}'
                      '・${_label(v.status)}'
                      '${v.isManual ? '' : '（旅行）'}',
                    ),
                    subtitle: v.memo.isEmpty ? null : Text(v.memo),
                    trailing: v.isManual ? const Icon(Icons.edit) : null,
                    onTap: v.isManual ? () => _editVisit(v) : null,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 訪問の履歴の編集の結果
class _VisitEdit {
  const _VisitEdit(this.status, this.date, this.memo, {this.delete = false});

  final VisitStatus status;
  final DateTime? date;
  final String memo;
  final bool delete;
}

/// 訪問の履歴を足す・直すダイアログ。直すときは消すこともできる
class _VisitDialog extends StatefulWidget {
  const _VisitDialog({
    required this.visit,
    required this.prefecture,
    required this.exists,
  });

  /// 直す記録（足すときは null）
  final VisitEntry? visit;
  final bool prefecture;

  /// 同じ段階・同じ日の地図の記録がもうあるか
  final bool Function(VisitStatus s, DateTime d) exists;

  @override
  State<_VisitDialog> createState() => _VisitDialogState();
}

class _VisitDialogState extends State<_VisitDialog> {
  late VisitStatus? _status = widget.visit?.status;
  late DateTime? _date = widget.visit?.date;
  late final _memo = TextEditingController(text: widget.visit?.memo ?? '');

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.visit != null;
    final (s, d) = (_status, _date);
    // 日付のない記録は段階のボタンで付ける記録（地域ごとに1つ）なので、ここでは足さない。
    // 日付のない記録を直すときだけ、日付なしのまま保存できる
    final needsDate =
        d == null && widget.visit?.date != null || !editing && d == null;
    final duplicate = s != null && d != null && widget.exists(s, d);
    return AlertDialog(
      title: Text(editing ? '訪問の記録を直す' : '訪問の記録を追加'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DateField(
              label: '訪問日',
              dateName: '訪問日',
              value: _date,
              onChanged: (d) => setState(() => _date = d),
            ),
            if (needsDate)
              Text('訪問日を選んでください', style: Theme.of(context).textTheme.bodySmall),
            if (duplicate)
              Text(
                'この日のこの段階の記録はもうあります',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in VisitStatus.values)
                  ChoiceChip(
                    label: Text(s.labelFor(prefecture: widget.prefecture)),
                    selected: _status == s,
                    selectedColor: s.color.withValues(alpha: 0.35),
                    onSelected: (_) => setState(() => _status = s),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _memo,
              maxLines: 3,
              maxLength: RecordsStore.maxMemoLength,
              decoration: const InputDecoration(
                labelText: 'メモ',
                hintText: '例: 出張のついでに街歩き',
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (editing)
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              _VisitEdit(widget.visit!.status, null, '', delete: true),
            ),
            child: const Text('消す'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          // 段階と訪問日を選ぶまでは保存できない
          onPressed: s == null || needsDate || duplicate
              ? null
              : () => Navigator.pop(context, _VisitEdit(s, d, _memo.text)),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
