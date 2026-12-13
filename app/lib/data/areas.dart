import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// 都道府県名（コード 01〜47 の順）
const prefectureNames = [
  '北海道',
  '青森県',
  '岩手県',
  '宮城県',
  '秋田県',
  '山形県',
  '福島県',
  '茨城県',
  '栃木県',
  '群馬県',
  '埼玉県',
  '千葉県',
  '東京都',
  '神奈川県',
  '新潟県',
  '富山県',
  '石川県',
  '福井県',
  '山梨県',
  '長野県',
  '岐阜県',
  '静岡県',
  '愛知県',
  '三重県',
  '滋賀県',
  '京都府',
  '大阪府',
  '兵庫県',
  '奈良県',
  '和歌山県',
  '鳥取県',
  '島根県',
  '岡山県',
  '広島県',
  '山口県',
  '徳島県',
  '香川県',
  '愛媛県',
  '高知県',
  '福岡県',
  '佐賀県',
  '長崎県',
  '熊本県',
  '大分県',
  '宮崎県',
  '鹿児島県',
  '沖縄県',
];

String prefectureName(String code) => prefectureNames[int.parse(code) - 1];

/// 都道府県の地方（一覧の見出し・統計の集計に使う）
String regionOfPrefecture(String code) => switch (int.parse(code)) {
  1 => '北海道',
  <= 7 => '東北',
  <= 14 => '関東',
  <= 23 => '中部',
  <= 30 => '近畿',
  <= 35 => '中国',
  <= 39 => '四国',
  _ => '九州・沖縄',
};

/// 地方の並び順
const regionNames = ['北海道', '東北', '関東', '中部', '近畿', '中国', '四国', '九州・沖縄'];

/// 地図で色分けして踏破を記録する地域（都道府県・都市圏）に共通の部分
abstract interface class Region {
  /// 記録の ID（都道府県は PREF:13、都市圏は UEA2020:13100）
  String get id;
  String get displayName;

  /// 詳細の1行目（都道府県・分類など）
  String get summary;

  /// 詳細の2行目（なければ null）
  String? get detail;

  /// 地図をこの地域に合わせる範囲
  LatLngBounds get bounds;
}

LatLngBounds _bbox(List bbox) => LatLngBounds(
  southwest: LatLng((bbox[1] as num).toDouble(), (bbox[0] as num).toDouble()),
  northeast: LatLng((bbox[3] as num).toDouble(), (bbox[2] as num).toDouble()),
);

/// 都道府県（tools/build_uea.py が書き出す prefectures.json）。
/// 記録は都市圏とは別に持つが、地図の色は中心都市がその都道府県にある都市圏の段階より下にならない
class PrefectureInfo implements Region {
  PrefectureInfo.fromJson(Map<String, dynamic> j)
    : id = j['area_id'] as String,
      code = j['code'] as String,
      name = j['name'] as String,
      bounds = _bbox(j['bbox'] as List);

  @override
  final String id;

  /// 都道府県コード（01〜47）
  final String code;
  final String name;
  @override
  final LatLngBounds bounds;

  String get region => regionOfPrefecture(code);

  @override
  String get displayName => name;
  @override
  String get summary => region == '北海道' ? '北海道' : '$region地方';
  @override
  String? get detail => null;

  bool matches(String query) => name.contains(query);

  /// 都道府県の ID の頭
  static const idPrefix = 'PREF';
  static final _idPattern = RegExp(r'^PREF:(0[1-9]|[1-3][0-9]|4[0-7])$');

  /// 都道府県の ID として正しいか（PREF:01〜PREF:47）
  static bool isValidId(String id) => _idPattern.hasMatch(id);
}

class PrefectureIndex {
  PrefectureIndex._(this.prefectures)
    : byId = {for (final p in prefectures) p.id: p};

  /// 都道府県コード順（北から）
  final List<PrefectureInfo> prefectures;
  final Map<String, PrefectureInfo> byId;

  static Future<PrefectureIndex> load() async {
    final j = jsonDecode(
      await rootBundle.loadString('assets/data/prefectures.json'),
    ) as Map<String, dynamic>;
    return PrefectureIndex._([
      for (final p in (j['prefectures'] as List).cast<Map<String, dynamic>>())
        PrefectureInfo.fromJson(p),
    ]);
  }
}

/// 都市圏の属性（tools/build_uea.py が書き出す uea2020_areas.json）
class AreaInfo implements Region {
  AreaInfo.fromJson(Map<String, dynamic> j)
    : id = j['area_id'] as String,
      shortName = j['short_name'] as String,
      isMetropolitan = j['class'] == 'MEA',
      repName = j['rep_name'] as String,
      centerNames = j['center_names'] as String,
      memberCount = j['member_count'] as int,
      pref = j['pref'] as String,
      prefs = (j['prefs'] as List).cast<String>(),
      bounds = _bbox(j['bbox'] as List);

  @override
  final String id;
  final String shortName;

  /// 大都市雇用圏（MEA）なら true、小都市雇用圏（McEA）なら false
  final bool isMetropolitan;
  final String repName;
  final String centerNames;
  final int memberCount;

  /// 代表市町村の都道府県コード
  final String pref;

  /// 構成市町村の都道府県コード（県境をまたぐ都市圏は複数）
  final List<String> prefs;
  @override
  final LatLngBounds bounds;

  @override
  String get displayName => '$shortName都市圏';
  String get classLabel => isMetropolitan ? '大都市雇用圏' : '小都市雇用圏';
  @override
  String get summary =>
      '${prefectureName(pref)}・$classLabel・構成市町村 $memberCount';
  @override
  String? get detail => '中心都市: $centerNames';

  bool matches(String query) =>
      shortName.contains(query) ||
      centerNames.contains(query) ||
      repName.contains(query);
}

class AreaIndex {
  AreaIndex._(this.version, this.areas)
    : byId = {for (final a in areas) a.id: a};

  /// 都市圏データの版（例: UEA2020）。area_id の頭にも付いている（例: UEA2020:13100）
  final String version;

  /// 都道府県コード順（北から）
  final List<AreaInfo> areas;
  final Map<String, AreaInfo> byId;

  static Future<AreaIndex> load() async {
    final j = jsonDecode(
      await rootBundle.loadString('assets/data/uea2020_areas.json'),
    ) as Map<String, dynamic>;
    return AreaIndex._((j['version'] as String?) ?? '', [
      for (final a in (j['areas'] as List).cast<Map<String, dynamic>>())
        AreaInfo.fromJson(a),
    ]);
  }
}
