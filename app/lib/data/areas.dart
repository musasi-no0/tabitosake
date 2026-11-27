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

/// 都市圏の属性（tools/build_uea.py が書き出す uea2020_areas.json）
class AreaInfo {
  AreaInfo.fromJson(Map<String, dynamic> j)
    : id = j['area_id'] as String,
      shortName = j['short_name'] as String,
      isMetropolitan = j['class'] == 'MEA',
      repName = j['rep_name'] as String,
      centerNames = j['center_names'] as String,
      memberCount = j['member_count'] as int,
      pref = j['pref'] as String,
      prefs = (j['prefs'] as List).cast<String>(),
      bounds = LatLngBounds(
        southwest: LatLng(
          (j['bbox'][1] as num).toDouble(),
          (j['bbox'][0] as num).toDouble(),
        ),
        northeast: LatLng(
          (j['bbox'][3] as num).toDouble(),
          (j['bbox'][2] as num).toDouble(),
        ),
      );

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
  final LatLngBounds bounds;

  String get displayName => '$shortName都市圏';
  String get classLabel => isMetropolitan ? '大都市雇用圏' : '小都市雇用圏';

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
