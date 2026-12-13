import 'package:material_ui/material_ui.dart';

import '../data/areas.dart';
import '../data/records.dart';
import '../data/visit_status.dart';
import '../widgets/date_field.dart';

/// 地域（都道府県・都市圏）の詳細と踏破記録の編集。
///
/// 段階のボタンと訪問日の欄は、地図で付ける記録（手早い記録。1地域に1つ）を変える。鉄道・高速道路の
/// 「乗車済み・走行済み」のスイッチと乗車日・走行日の欄と同じ流れ（記録があれば欄はその記録の日付、
/// なければ記録するときの日付）。別の日の訪問は訪問の履歴（S-3-4）に足し、いくつでも持てる。地図の色は手早い記録・履歴・都市圏から来る段階のうち一番上で、
/// 履歴や都市圏の記録より下の段階のボタンは押せない（docs/visit-history-design.md）。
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
    final controller = TextEditingController(text: _store.area(_id).memo);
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

  /// 訪問の履歴を足す・直す・消す。
  /// 地図の記録と同じ段階で、地図の記録の訪問日より前（または訪問日が空）の日付を記録するときは、
  /// 地図の記録の訪問日も書き直すか確かめる（docs/visit-history-design.md）
  Future<void> _editVisit(VisitEntry? visit) async {
    final result = await showDialog<_VisitEdit>(
      context: context,
      builder: (_) => _VisitDialog(visit: visit, prefecture: _prefecture),
    );
    if (result == null || !mounted) return;
    final rec = _store.area(_id);
    final d = result.date;
    var rewrite = false;
    if (!result.delete &&
        d != null &&
        rec.top == result.status &&
        (rec.date == null || d.isBefore(rec.date!))) {
      rewrite = await _confirmRewrite(rec, d) ?? false;
      if (!mounted) return;
    }
    await _run(
      () => _store.runAsOne([
        () async {
          if (result.delete) {
            await _store.deleteVisit(visit!.id);
          } else if (visit == null) {
            await _store.addVisit(
              _id,
              result.status,
              date: d,
              memo: result.memo,
            );
          } else {
            await _store.updateVisit(
              VisitEntry(
                id: visit.id,
                areaId: _id,
                status: result.status,
                date: d,
                memo: result.memo,
              ),
            );
          }
        },
        // 前の訪問日があれば履歴に移す（同じ段階が2回あった場合に、前の日付も残すため）
        if (rewrite) () => _store.rewriteVisitDate(_id, d!),
      ]),
      done: rewrite ? '訪問日を${dateLabel(d!)}に書き直しました' : null,
    );
  }

  /// 地図の記録の訪問日を書き直すか確かめる。閉じたら null
  Future<bool?> _confirmRewrite(AreaRecord rec, DateTime d) {
    final stage = _label(rec.top);
    final old = rec.date;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('訪問日を書き直しますか？'),
        content: Text(
          '地図の記録の訪問日（$stageになった日）を${dateLabel(d)}に書き直しますか？'
          '${old == null ? '' : '\n${dateLabel(old)}の$stageの記録は、訪問の履歴に残します。'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('書き直さない'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('書き直す'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final region = widget.region;
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final rec = _store.area(_id);
        final status = _store.status(_id);
        final floor = _store.floorOf(_id);
        // 訪問の履歴に、地図の記録（段階と訪問日）も加えて日付の順に並べる
        final mapEntry = rec.top == null
            ? null
            : VisitEntry(id: -1, areaId: _id, status: rec.top!, date: rec.date);
        final timeline = [?mapEntry, ..._store.visitsOf(_id)]
          ..sort(VisitEntry.newestFirst);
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
                    // 選んでいる段階（青地）は地図の色。段階は1つだけで、選んでいる段階をもう一度押すと
                    // 未踏（下限があれば下限）に戻る。履歴や都市圏の記録より下には下げられないので押せない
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
                                  // 記録がまだなければ、選んでおいた訪問日を付ける
                                  date: rec.top == null ? _date : null,
                                ),
                              ),
                      ),
                  ],
                ),
                // 地図で付けた記録があればその訪問日を直し、なければ記録するときの訪問日を選んでおく
                if (rec.top != null)
                  DateField(
                    label: '訪問日',
                    dateName: '訪問日',
                    value: rec.date,
                    onChanged: (d) => _run(() => _store.setVisitDate(_id, d)),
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
                  title: Text(rec.memo.isEmpty ? 'メモなし' : rec.memo),
                  trailing: const Icon(Icons.edit),
                  onTap: _editMemo,
                ),
                const Divider(),
                Row(
                  children: [
                    Text('訪問の履歴', style: t.titleSmall),
                    const Spacer(),
                    OutlinedButton.icon(
                      onPressed: () => _editVisit(null),
                      icon: const Icon(Icons.add),
                      label: const Text('記録を追加'),
                    ),
                  ],
                ),
                if (timeline.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('なし', style: t.bodyMedium),
                  ),
                // 地図の記録も日付の順に並べる（直すのは上の段階のボタンと訪問日の欄で行う）
                for (final v in timeline)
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
                      '${identical(v, mapEntry) ? '（地図の記録）' : ''}',
                    ),
                    subtitle: v.memo.isEmpty ? null : Text(v.memo),
                    trailing: identical(v, mapEntry)
                        ? null
                        : const Icon(Icons.edit),
                    onTap: identical(v, mapEntry) ? null : () => _editVisit(v),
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
  const _VisitDialog({required this.visit, required this.prefecture});

  /// 直す記録（足すときは null）
  final VisitEntry? visit;
  final bool prefecture;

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
          // 段階を選ぶまでは保存できない
          onPressed: _status == null
              ? null
              : () => Navigator.pop(
                  context,
                  _VisitEdit(_status!, _date, _memo.text),
                ),
          child: const Text('保存'),
        ),
      ],
    );
  }
}
