import 'package:material_ui/material_ui.dart';

import '../data/records.dart';
import '../data/visit_status.dart';

/// 地域の一覧（都道府県・都市圏）の選択モード。選んだ地域の段階をまとめて変え、
/// 「元に戻す」の通知を出す。一覧の State に混ぜて使う
mixin RegionSelection<T extends StatefulWidget> on State<T> {
  RecordsStore get store;

  /// 単位の名前（通知などに使う。例: 都道府県）
  String get unitName;

  /// 都道府県の一覧なら true（段階の表示名が違う）
  bool get prefecture;

  /// 選択モードなら選んだ地域の ID（選択モードでなければ null）
  Set<String>? selected;

  /// この画面だけの通知（画面を閉じたら一緒に消える）。Scaffold を [ScaffoldMessenger] で包んで使う
  final messengerKey = GlobalKey<ScaffoldMessengerState>();

  /// 次の操作をしたら「元に戻す」の通知を消す（押し間違いを防ぐ）
  void act(VoidCallback f) {
    messengerKey.currentState?.hideCurrentSnackBar();
    setState(f);
  }

  /// 選んだ地域の段階をまとめて変える
  Future<void> bulkEdit() async {
    final ids = selected!;
    String label(VisitStatus? s) =>
        s?.labelFor(prefecture: prefecture) ?? VisitStatus.unvisitedLabel;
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
              Text(label(s)),
            ],
          ),
        );
        return SimpleDialog(
          title: Text('${ids.length} $unitNameの段階'),
          children: [
            for (final s in VisitStatus.values.reversed) option(s),
            option(null),
          ],
        );
      },
    );
    if (choice == null || !mounted) return;
    final (s,) = choice;
    final n = await store.setStatusMany(ids, s);
    if (!mounted) return;
    // 履歴や都市圏の記録があって、選んだ段階まで下げられなかった地域
    final blocked = ids.where((id) => store.status(id) != s).length;
    setState(() => selected = null);
    messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            (n == 0
                    ? '変わった$unitNameはありません'
                    : '$n $unitNameを「${label(s)}」にしました') +
                (blocked == 0
                    ? ''
                    : '\n$blocked $unitNameは、訪問の履歴などの記録があるため下げられませんでした'),
          ),
          // 操作ボタンがあっても数秒で消す（残り続けると押し間違えやすい）
          persist: false,
          duration: const Duration(seconds: 4),
          action: n == 0
              ? null
              : SnackBarAction(
                  label: '元に戻す',
                  onPressed: () async {
                    await store.undo();
                    if (mounted) setState(() {});
                  },
                ),
        ),
      );
  }

  /// 選択モードに入るボタン。[onEnter] で段階の絞り込みを解除する
  /// （選択モードでは段階のチップを隠す。押すと段階が付くように見えるため）
  Widget selectModeButton(VoidCallback onEnter) => IconButton(
    tooltip: 'まとめて変更',
    icon: const Icon(Icons.checklist),
    onPressed: () => act(() {
      selected = {};
      onEnter();
    }),
  );

  /// 選択モードの AppBar。「すべて選択」は表示している（絞り込んだ）地域 [visibleIds] が対象
  AppBar selectionAppBar(Iterable<String> visibleIds) {
    final sel = selected!;
    final all = sel.containsAll(visibleIds);
    return AppBar(
      leading: IconButton(
        tooltip: '選択をやめる',
        icon: const Icon(Icons.close),
        onPressed: () => act(() => selected = null),
      ),
      title: Text('${sel.length} 件を選択'),
      actions: [
        TextButton(
          onPressed: () => act(
            () => all ? sel.removeAll(visibleIds) : sel.addAll(visibleIds),
          ),
          child: Text(all ? '選択を解除' : 'すべて選択'),
        ),
      ],
    );
  }

  /// 選択モードの下のボタン（選択モードでなければ null）
  Widget? bulkEditBar() {
    final sel = selected;
    if (sel == null) return null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        // 操作のボタンは白地にする（塗りつぶしは「選ばれた状態」に見えるため）
        child: OutlinedButton.icon(
          onPressed: sel.isEmpty ? null : bulkEdit,
          icon: const Icon(Icons.edit),
          label: const Text('段階を変える'),
        ),
      ),
    );
  }

  /// 一覧の1行。選択モードではチェックボックスを付け、そうでなければ押すと [onTap]
  Widget regionTile({
    required String id,
    required Widget leading,
    required Widget title,
    required Widget subtitle,
    required VoidCallback onTap,
  }) {
    final sel = selected;
    if (sel == null) {
      return ListTile(
        leading: leading,
        title: title,
        subtitle: subtitle,
        onTap: () {
          messengerKey.currentState?.hideCurrentSnackBar();
          onTap();
        },
      );
    }
    return CheckboxListTile(
      controlAffinity: ListTileControlAffinity.leading,
      secondary: leading,
      title: title,
      subtitle: subtitle,
      value: sel.contains(id),
      onChanged: (v) => act(() => v! ? sel.add(id) : sel.remove(id)),
    );
  }
}
