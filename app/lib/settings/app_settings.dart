import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../map/map_mode.dart';

/// アプリ全体の設定。端末の DB（AppMeta）に保存し、記録のバックアップには含めない
/// （端末ごとの表示の好みで、記録ではないため）
class AppSettings extends ChangeNotifier {
  AppSettings(this._db);

  final AppDatabase _db;
  final Map<String, bool> _flags = {};

  static String overlayKey(MapMode mode, MapOverlay overlay) =>
      'setting.map.${mode.name}.${overlay.name}';

  Future<void> load() async {
    for (final mode in MapMode.values) {
      for (final overlay in MapOverlay.values) {
        final key = overlayKey(mode, overlay);
        final value = await _db.meta(key);
        if (value != null) _flags[key] = value == 'true';
      }
    }
  }

  /// そのモードで線を重ねるか。決めていなければ線の種類ごとの既定（[MapOverlay.defaultShownIn]）
  bool showOverlay(MapMode mode, MapOverlay overlay) =>
      overlay.isFixedIn(mode) ||
      (_flags[overlayKey(mode, overlay)] ?? overlay.defaultShownIn(mode));

  Future<void> setOverlay(MapMode mode, MapOverlay overlay, bool show) async {
    if (overlay.isFixedIn(mode)) return;
    final key = overlayKey(mode, overlay);
    if (_flags[key] == show) return;
    _flags[key] = show;
    notifyListeners();
    await _db.setMeta(key, '$show');
  }
}
