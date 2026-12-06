/// 地図のモード。都道府県と都市圏は塗り分けを切り替え、同時には塗らない
enum MapMode {
  prefectures('都道府県'),
  areas('都市圏'),
  rail('鉄道');

  const MapMode(this.label);

  final String label;
}

/// 地図に重ねる線の種類。国道などを加えるときはここに足す
enum MapOverlay {
  rail('鉄道');

  const MapOverlay(this.label);

  final String label;

  /// そのモードで常に出す（設定で消せない）組み合わせ。鉄道モードの鉄道は操作の対象なので消さない
  bool isFixedIn(MapMode mode) => switch (this) {
    MapOverlay.rail => mode == MapMode.rail,
  };
}
