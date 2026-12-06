import 'package:material_ui/material_ui.dart';

import '../map/map_mode.dart';
import 'app_settings.dart';

/// 設定の画面
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          children: [
            heading('地図に重ねる線'),
            // 切り替えられる線があるモードだけを出す（鉄道モードの鉄道は常に出す）
            for (final mode in MapMode.values)
              if (MapOverlay.values.any((o) => !o.isFixedIn(mode))) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Text(
                    '${mode.label}モード',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                for (final overlay in MapOverlay.values)
                  if (!overlay.isFixedIn(mode))
                    SwitchListTile(
                      contentPadding: const EdgeInsets.only(
                        left: 32,
                        right: 16,
                      ),
                      title: Text(overlay.label),
                      value: settings.showOverlay(mode, overlay),
                      onChanged: (v) => settings.setOverlay(mode, overlay, v),
                    ),
              ],
          ],
        ),
      ),
    );
  }
}
