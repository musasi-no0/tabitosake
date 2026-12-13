import 'package:material_ui/material_ui.dart';

/// 都道府県・都市圏の踏破状況。フラグは独立して持つが、地図の色は一番上の段階で決める。
/// 並びは下の段階から上の段階の順（docs/project-overview.md「踏破状況の定義」）。
/// 色は段階の順に色相を変える（黄 → 橙 → 緑 → 青 → 紫）。乗車済みの線の赤と紛れないようにする。
enum VisitStatus {
  passed('通過', 'passed', Color(0xFFF2D95C)),
  alighted('降車', 'alighted', Color(0xFFF08C3A)),
  walked('街歩き', 'walked', Color(0xFF3FA66B)),
  stayed('宿泊', 'stayed', Color(0xFF2F6DB5)),
  lived('居住', 'lived', Color(0xFF7A3E9E));

  const VisitStatus(this.label, this.key, this.color);

  /// 都市圏での表示名
  final String label;

  /// 表示名。都道府県では「街歩き」が合わないので「訪問」と出す（仕事で行った場合も含む）。
  /// 記録の値（[key]）は都道府県・都市圏で共通
  String labelFor({required bool prefecture}) =>
      prefecture && this == walked ? '訪問' : label;

  /// 記録データ（JSON）のキー
  final String key;
  final Color color;

  /// 未踏（どのフラグも立っていない）の色
  static const unvisitedColor = Color(0xFFBDBDBD);
  static const unvisitedLabel = '未踏';

  /// 立っているフラグのうち一番上の段階。なければ null（未踏）。
  static VisitStatus? top(Set<VisitStatus> flags) {
    for (final s in values.reversed) {
      if (flags.contains(s)) return s;
    }
    return null;
  }

  /// 記録データのキー（[key]）から段階を引く。知らないキーなら null
  static VisitStatus? fromKey(String key) {
    for (final s in values) {
      if (s.key == key) return s;
    }
    return null;
  }
}

/// MapLibre のスタイルに渡す色文字列（#RRGGBB）
String cssColor(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
