import 'package:material_ui/material_ui.dart';

import '../data/line_graph.dart';

/// 地図のモード。都道府県と都市圏は塗り分けを切り替え、同時には塗らない。
/// 鉄道と高速道路は線をタップして記録する
enum MapMode {
  prefectures('都道府県', Icons.map_outlined, null),
  areas('都市圏', Icons.location_city, null),
  rail('鉄道', Icons.train, Network.rail),
  expressway('高速道路', Icons.add_road, Network.expressway);

  const MapMode(this.label, this.icon, this.network);

  final String label;
  final IconData icon;

  /// 線をタップして記録するモードなら、そのネットワーク
  final Network? network;
}

/// 地図に重ねる線の種類。国道などを加えるときはここに足す
enum MapOverlay {
  rail('鉄道'),
  expressway('高速道路');

  const MapOverlay(this.label);

  final String label;

  /// そのモードで常に出す（設定で消せない）組み合わせ。線を記録するモードの線は操作の対象なので消さない
  bool isFixedIn(MapMode mode) => switch (this) {
    MapOverlay.rail => mode == MapMode.rail,
    MapOverlay.expressway => mode == MapMode.expressway,
  };

  /// 設定を決めていないときに重ねるか。鉄道は設定を作る前と同じく重ねる（高速道路モードでは
  /// 道路を見やすくするため重ねない）。高速道路は後から加えたので、今までの見た目を変えないよう重ねない
  bool defaultShownIn(MapMode mode) => switch (this) {
    MapOverlay.rail => mode != MapMode.expressway,
    MapOverlay.expressway => false,
  };
}
