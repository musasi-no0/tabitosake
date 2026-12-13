import 'package:material_ui/material_ui.dart';

/// 日付の表示（例: 2025年8月1日）
String dateLabel(DateTime d) => '${d.year}年${d.month}月${d.day}日';

/// 日付（乗車日・走行日・訪問日）を選ぶ（今日より後は選べない）。選ばずに閉じたら null
Future<DateTime?> pickDate(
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

/// 日付（乗車日・走行日・訪問日）の欄（なし／日付）。押すと日付を選び、バツで消す
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = '乗車日',
    this.dateName = '乗車日',
    this.clearable = true,
  });

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final String label;

  /// 日付の呼び名（乗車日・走行日・訪問日）。日付を選ぶ画面と消すボタンに出す
  final String dateName;

  /// バツで日付を消せるか。記録から計算して出す日付（初乗車日など）は直すだけにする
  final bool clearable;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: const Icon(Icons.event),
      title: Text('$label: ${v == null ? 'なし' : dateLabel(v)}'),
      onTap: () async {
        final d = await pickDate(context, v, helpText: dateName);
        if (d != null) onChanged(d);
      },
      trailing: v == null || !clearable
          ? const Icon(Icons.edit_calendar)
          : IconButton(
              tooltip: '$dateNameを消す',
              icon: const Icon(Icons.close),
              onPressed: () => onChanged(null),
            ),
    );
  }
}
