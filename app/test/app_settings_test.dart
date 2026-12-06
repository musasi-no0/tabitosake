import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabitosake/data/database.dart';
import 'package:tabitosake/data/visit_status.dart';
import 'package:tabitosake/map/map_mode.dart';
import 'package:tabitosake/map/map_style.dart';
import 'package:tabitosake/settings/app_settings.dart';

void main() {
  styleTests();

  test('決めていなければ線を重ねる', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    for (final mode in MapMode.values) {
      expect(settings.showOverlay(mode, MapOverlay.rail), isTrue);
    }
  });

  test('モードごとに切り替えられ、読み込み直しても残る', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    var notified = 0;
    settings.addListener(() => notified++);
    await settings.setOverlay(MapMode.areas, MapOverlay.rail, false);
    expect(notified, 1);
    expect(settings.showOverlay(MapMode.areas, MapOverlay.rail), isFalse);
    expect(settings.showOverlay(MapMode.prefectures, MapOverlay.rail), isTrue);

    final reloaded = AppSettings(db);
    await reloaded.load();
    expect(reloaded.showOverlay(MapMode.areas, MapOverlay.rail), isFalse);
    expect(reloaded.showOverlay(MapMode.prefectures, MapOverlay.rail), isTrue);
  });

  test('鉄道モードの鉄道は消せない', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final settings = AppSettings(db);
    await settings.load();
    await settings.setOverlay(MapMode.rail, MapOverlay.rail, false);
    expect(settings.showOverlay(MapMode.rail, MapOverlay.rail), isTrue);
    expect(
      await db.meta(AppSettings.overlayKey(MapMode.rail, MapOverlay.rail)),
      isNull,
    );
  });
}

/// スタイルの層の表示（visibility）を ID ごとに取り出す
Map<String, String?> _visibility(String styleJson) => {
  for (final l in (jsonDecode(styleJson) as Map)['layers'] as List)
    (l as Map)['id'] as String: (l['layout'] as Map?)?['visibility'] as String?,
};

String _style(Set<MapOverlay> overlays) => MapStyle.build(
  ueaPath: '/uea.pmtiles',
  railPath: '/rail.pmtiles',
  areasByStatus: {for (final s in VisitStatus.values) s: const []},
  riddenSegments: const {},
  overlays: overlays,
);

void styleTests() {
  test('重ねない線の層は最初から隠す', () {
    final hidden = _visibility(_style(const {}));
    for (final id in MapStyle.railLayers) {
      expect(hidden[id], 'none', reason: id);
    }
    final shown = _visibility(_style(const {MapOverlay.rail}));
    for (final id in MapStyle.railLayers) {
      expect(shown[id], isNot('none'), reason: id);
    }
  });
}
