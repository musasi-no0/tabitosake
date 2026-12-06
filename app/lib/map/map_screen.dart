import 'dart:convert';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../areas/area_list_screen.dart';
import '../areas/prefecture_list_screen.dart';
import '../data/areas.dart';
import '../data/asset_installer.dart';
import '../data/database.dart';
import '../data/rail_graph.dart';
import '../data/records.dart';
import '../data/visit_status.dart';
import '../rail/rail_sheets.dart';
import '../rail/route_list_screen.dart';
import '../stats/stats_screen.dart';
import '../perf.dart';
import '../settings/app_settings.dart';
import '../settings/settings_screen.dart';
import 'map_mode.dart';
import 'map_style.dart';

/// 都市圏と鉄道の地図。
/// 都市圏モードでは都市圏をタップして踏破記録を、鉄道モードでは区間をタップして乗車記録を編集する。
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  MapLibreMapController? _controller;
  bool _styleLoaded = false;

  /// 起動時は都道府県（一般の旅行者がまず目指す単位。地図のスタイルも都道府県で始まる）
  MapMode _mode = MapMode.prefectures;
  final AppDatabase _db = AppDatabase();
  late final RecordsStore _store = RecordsStore(_db);
  late final AppSettings _settings = AppSettings(_db);
  late RailGraph _graph;
  late AreaIndex _areas;
  late PrefectureIndex _prefs;
  late final Future<String> _setup = _prepare();

  /// 初期表示の範囲（日本全体。南西諸島・小笠原は外れてよい）
  static final _japan = LatLngBounds(
    southwest: const LatLng(30.0, 128.5),
    northeast: const LatLng(45.6, 146.0),
  );

  Future<String> _prepare() async {
    final total = Stopwatch()..start();
    final uea = await Perf.measure(
      'install uea2020',
      () => AssetInstaller.install('uea2020.pmtiles'),
    );
    final rail = await Perf.measure(
      'install rail',
      () => AssetInstaller.install('rail.pmtiles'),
    );
    _graph = await Perf.measure('RailGraph.load', RailGraph.load);
    _areas = await Perf.measure('AreaIndex.load', AreaIndex.load);
    _prefs = await Perf.measure('PrefectureIndex.load', PrefectureIndex.load);
    await Perf.measure('store.load', _store.load);
    await _settings.load();
    // 区間データの作り直しで区間IDが変わっていたら、乗車記録を今の区間に移す
    final migrated = await Perf.measure(
      'migrateRetired',
      () => _store.migrateRetired(_graph),
    );
    if (Perf.enabled) {
      debugPrint('perf: prepare ${total.elapsedMilliseconds}ms');
    }
    if (migrated > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('鉄道の区間データの更新にあわせて、乗車記録を引き継ぎました（$migrated 区間）'),
          ),
        );
      });
    }
    _store.addListener(_applyRecordsToMap);
    _settings.addListener(_onSettingsChanged);
    return MapStyle.build(
      ueaPath: uea,
      railPath: rail,
      areasByStatus: _store.areasByTopStatus(),
      riddenSegments: _store.riddenSegments,
      overlays: _overlaysFor(_mode),
    );
  }

  @override
  void dispose() {
    _store.removeListener(_applyRecordsToMap);
    _settings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  /// 記録の変更を地図の色に反映する（層ごとのフィルタを差し替える）
  Future<void> _applyRecordsToMap() async {
    final c = _controller;
    if (c == null || !_styleLoaded) return;
    final byStatus = _store.areasByTopStatus();
    // 都道府県と都市圏の ID は形が違うので（PREF:13、UEA2020:13100）、同じ一覧をどちらにも使える
    for (final s in VisitStatus.values) {
      final filter = MapStyle.inFilter('area_id', byStatus[s]!);
      await c.setLayerFilter(MapStyle.areaLayerId(s), filter);
      await c.setLayerFilter(MapStyle.prefLayerId(s), filter);
    }
    await c.setLayerFilter(
      MapStyle.railRiddenLayer,
      MapStyle.riddenFilter(_store.riddenSegments),
    );
  }

  /// 区間を強調表示し、地図をその範囲に合わせる（空なら強調を消す）
  Future<void> _highlight(List<RailSegment> segments) async {
    final c = _controller;
    if (c == null || !_styleLoaded) return;
    final size = MediaQuery.sizeOf(context);
    await c.setLayerFilter(
      MapStyle.railSelectionLayer,
      MapStyle.inFilter('seg_id', segments.map((s) => s.id)),
    );
    if (segments.isEmpty) return;
    await c.animateCamera(
      CameraUpdate.newLatLngBounds(
        _graph.bounds(segments),
        left: 80,
        top: 80,
        right: 80,
        bottom: size.height * 0.45, // 下のシートに隠れないように
      ),
    );
  }

  final _scaffoldKey = GlobalKey<ScaffoldState>();

  /// 鉄道のシート（区間・範囲）。地図の操作（拡大・移動）を続けられるよう、モーダルにしない
  PersistentBottomSheetController? _railSheet;

  /// 鉄道のシートを開き、閉じるまで待つ。開いているシートは閉じて差し替える。
  /// 閉じたとき、ほかのシートが開いていなければ強調を消す。
  Future<void> _showRailSheet(Widget child) async {
    _railSheet?.close();
    // 「元に戻す」は、このシートで変えたときだけ出す（前のシートでの変更を取り消させない）
    _store.forgetUndo();
    final sheet = _scaffoldKey.currentState!.showBottomSheet(
      (_) => child,
      showDragHandle: true,
    );
    _railSheet = sheet;
    await sheet.closed;
    if (_railSheet != sheet) return;
    _railSheet = null;
    await _highlight(const []);
  }

  Future<void> _openRange(RailRoute route) => _showRailSheet(
    RangeSheet(
      route: route,
      graph: _graph,
      store: _store,
      highlight: _highlight,
    ),
  );

  Future<void> _openRouteList() async {
    final route = await Navigator.push<RailRoute>(
      context,
      MaterialPageRoute(
        builder: (_) => RouteListScreen(graph: _graph, store: _store),
      ),
    );
    if (route == null || !mounted) return;
    // 選んだ路線を強調して見せるので、鉄道を消せる都道府県・都市圏モードからは鉄道モードに移る
    if (_mode != MapMode.rail) {
      setState(() => _mode = MapMode.rail);
      await _applyMode();
    }
    await _openRange(route);
  }

  Future<void> _onMapClick(Point<double> point) =>
      _mode == MapMode.rail ? _onRailClick(point) : _onRegionClick(point);

  Future<void> _onRailClick(Point<double> point) async {
    final c = _controller;
    if (c == null) return;
    final sw = Stopwatch()..start();
    // 線は細くてタップしにくいので、タップ位置の周りも含めて探す
    const r = 14.0;
    final features = await c.queryRenderedFeaturesInRect(
      Rect.fromLTRB(point.x - r, point.y - r, point.x + r, point.y + r),
      MapStyle.railHitLayers,
      null,
    );
    // 当たった区間は路線ごとに1つにまとめる（タップ位置に一番近い区間）。
    // 並走する別の路線が残ったときだけ、どれかを選んでもらう
    final tap = await c.toLatLng(point);
    final nearest = <RailRoute, (RailSegment, double)>{};
    for (final f in features) {
      final m = f as Map;
      final seg = _graph.segments[(m['properties'] as Map)['seg_id']];
      if (seg == null) continue;
      final d = _distanceToGeometry(tap, m['geometry'] as Map?);
      final cur = nearest[seg.route];
      if (cur == null || d < cur.$2) nearest[seg.route] = (seg, d);
    }
    final candidates =
        (nearest.values.toList()..sort((a, b) => a.$2.compareTo(b.$2)))
            .map((e) => e.$1)
            .toList();
    if (Perf.enabled) {
      debugPrint(
        'perf: rail tap query ${sw.elapsedMilliseconds}ms '
        '(features=${features.length})',
      );
    }
    if (!mounted) return;
    if (candidates.isEmpty) {
      _railSheet?.close(); // 線のない所をタップしたら選択を解除する
      return;
    }
    final seg = candidates.length == 1
        ? candidates.first
        : await _chooseSegment(candidates);
    if (seg == null || !mounted) return;
    // 路線全体を強調し、どこからどこまで乗ったかを見られるようにする
    await _highlight(seg.route.segments);
    if (!mounted) return;
    await _showRailSheet(
      SegmentSheet(
        segment: seg,
        graph: _graph,
        store: _store,
        highlight: _highlight,
        onPickRange: _openRange,
      ),
    );
  }

  /// タップ位置から線（GeoJSON の LineString / MultiLineString）までの距離（度、経度は緯度で補正）
  static double _distanceToGeometry(LatLng p, Map? geometry) {
    final type = geometry?['type'];
    final coords = geometry?['coordinates'] as List?;
    if (coords == null) return double.infinity;
    final lines = type == 'MultiLineString' ? coords : [coords];
    final k = cos(p.latitude * pi / 180);
    var best = double.infinity;
    for (final line in lines.cast<List>()) {
      for (var i = 0; i + 1 < line.length; i++) {
        final a = line[i] as List, b = line[i + 1] as List;
        final ax = ((a[0] as num) - p.longitude) * k,
            ay = (a[1] as num) - p.latitude;
        final bx = ((b[0] as num) - p.longitude) * k,
            by = (b[1] as num) - p.latitude;
        final dx = bx - ax, dy = by - ay;
        final len2 = dx * dx + dy * dy;
        final t = len2 == 0
            ? 0.0
            : (-(ax * dx + ay * dy) / len2).clamp(0.0, 1.0);
        final x = ax + t * dx, y = ay + t * dy;
        best = min(best, x * x + y * y);
      }
    }
    return sqrt(best);
  }

  Future<RailSegment?> _chooseSegment(List<RailSegment> candidates) {
    String name(int n, RailRoute r) => _graph.nodeLabel(n, r);
    return showDialog<RailSegment>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('区間を選んでください'),
        children: [
          for (final s in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, s),
              child: ListTile(
                leading: Icon(
                  _store.isRidden(s.id)
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                ),
                title: Text(s.route.label),
                subtitle: Text(
                  !_graph.hasStationNames(s)
                      ? '${s.route.operator}・廃線区間'
                      : '${s.route.operator}・${name(s.from, s.route)} ― ${name(s.to, s.route)}',
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// そのモードで重ねる線（鉄道など）
  Set<MapOverlay> _overlaysFor(MapMode mode) => {
    for (final o in MapOverlay.values)
      if (_settings.showOverlay(mode, o)) o,
  };

  void _onSettingsChanged() {
    setState(() {}); // 凡例を作り直す
    _applyMode();
  }

  /// モードに合わせて層を出し分ける。都道府県モードは都道府県の塗りと境界、都市圏モードは都市圏の
  /// 塗りと境界だけを出す。鉄道モードは塗りを消し、背景地図を薄くして線を見やすくする（都市圏の境界は残す）。
  /// 重ねる線（鉄道など）は設定に従う
  Future<void> _applyMode() async {
    final c = _controller;
    if (c == null || !_styleLoaded) return;
    final m = _mode;
    final overlays = _overlaysFor(m);
    final visible = <String, bool>{
      for (final o in MapOverlay.values)
        for (final id in MapStyle.overlayLayers(o)) id: overlays.contains(o),
      for (final id in MapStyle.prefLayers) id: m == MapMode.prefectures,
      for (final id in MapStyle.areaLayers) id: m == MapMode.areas,
      MapStyle.areaLineLayer: m != MapMode.prefectures,
      MapStyle.baseLayer: m != MapMode.rail,
      MapStyle.baseDimLayer: m == MapMode.rail,
    };
    // 1つずつ待つと切り替わりが遅く見えるので、まとめて送る
    await Future.wait([
      for (final e in visible.entries) c.setLayerVisibility(e.key, e.value),
    ]);
  }

  Future<void> _onRegionClick(Point<double> point) async {
    final c = _controller;
    if (c == null) return;
    final prefs = _mode == MapMode.prefectures;
    final features = await c.queryRenderedFeatures(point, [
      prefs ? MapStyle.prefHitLayer : MapStyle.areaHitLayer,
    ], null);
    if (!mounted) return;
    // MapLibre は穴の開いた地域（例: 瑞穂・日高・毛呂山を囲む東京都市圏）でも、穴の中のタップを
    // 当たりとして返すことがある。囲まれた地域は囲む地域より範囲が必ず小さいので、
    // 当たった地域が複数あれば、範囲がいちばん小さいものを開く
    final hits = <Region>[
      for (final f in features)
        if ((prefs ? _prefs.byId : _areas.byId)[((f as Map)['properties']
                as Map)['area_id']]
            case final Region r)
          r,
    ];
    if (Perf.enabled) debugPrint('perf: region tap ${hits.map((r) => r.id)}');
    if (hits.isEmpty) return;
    double size(Region r) =>
        (r.bounds.northeast.latitude - r.bounds.southwest.latitude) *
        (r.bounds.northeast.longitude - r.bounds.southwest.longitude);
    hits.sort((a, b) => size(a).compareTo(size(b)));
    await _openRegion(hits.first);
  }

  Future<void> _openRegion(Region region) {
    // 「元に戻す」は、このシートで変えたときだけ出す（前に別の所で変えたものを取り消させない）
    _store.forgetUndo();
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => RegionSheet(region: region, store: _store),
    );
  }

  // ------------------------------------------------------------ メニュー

  Future<void> _openAreaList() => _openRegionList(
    MapMode.areas,
    (_) => AreaListScreen(index: _areas, store: _store),
  );

  Future<void> _openPrefectureList() => _openRegionList(
    MapMode.prefectures,
    (_) => PrefectureListScreen(index: _prefs, store: _store),
  );

  /// 一覧で選んだ地域に地図を合わせ、詳細を開く
  Future<void> _openRegionList(MapMode mode, WidgetBuilder builder) async {
    final region = await Navigator.push<Region>(
      context,
      MaterialPageRoute(builder: builder),
    );
    if (region == null || !mounted) return;
    final bottom = MediaQuery.sizeOf(context).height * 0.4;
    if (_mode != mode) {
      setState(() => _mode = mode);
      await _applyMode();
    }
    await _controller?.animateCamera(
      CameraUpdate.newLatLngBounds(
        region.bounds,
        left: 80,
        top: 80,
        right: 80,
        bottom: bottom,
      ),
    );
    if (mounted) await _openRegion(region);
  }

  void _openStats() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => StatsScreen(
        index: _areas,
        prefectures: _prefs,
        graph: _graph,
        store: _store,
      ),
    ),
  );

  void _openSettings() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => SettingsScreen(settings: _settings)),
  );

  Future<void> _export() async {
    final messenger = ScaffoldMessenger.of(context);
    final json = await _store.exportJson(DataVersions.of(_graph, _areas));
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    // 保存先は Android の保存画面で選ぶ（端末内・Google ドライブなど）
    final uri = await FilePicker.saveFile(
      fileName: 'tabitosake-$stamp.json',
      bytes: utf8.encode(json),
      mimeType: 'application/json',
      dialogTitle: '記録の保存先',
    );
    if (uri != null) {
      messenger.showSnackBar(const SnackBar(content: Text('記録を保存しました')));
    }
  }

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (files.isEmpty || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('記録を読み込む'),
        content: const Text('いまの記録はすべて、読み込むファイルの内容に置き換わります。よろしいですか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('置き換える'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    void fail(String message) =>
        messenger.showSnackBar(SnackBar(content: Text('読み込めませんでした: $message')));
    try {
      // 中身を読む前に大きさを確かめる（巨大なファイルでメモリを使い切らないように）
      // 大きさが分からないとき（null）は、読んだあとに importJson が確かめる
      if ((await files.first.length() ?? 0) > RecordsStore.maxBackupBytes) {
        return fail('ファイルが大きすぎます');
      }
      final r = await _store.importJson(
        utf8.decode(await files.first.readAsBytes()),
        BackupCheck.of(_graph, _areas),
      );
      // 古い区間データの版で書き出したバックアップなら、今の区間に引き継ぐ
      final migrated = await _store.migrateRetired(_graph, force: true);
      final broken = r.brokenAreas + r.brokenRides;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '読み込みました（都市圏 ${r.areas} 件、区間 ${r.rides} 件'
            '${migrated > 0 ? '、新しい区間データに $migrated 区間を引き継ぎ' : ''}）'
            '${broken > 0 ? '\n壊れたIDの記録 $broken 件（都市圏 ${r.brokenAreas}、区間 ${r.brokenRides}）は除きました' : ''}',
          ),
        ),
      );
    } on FormatException catch (e) {
      fail(e.message);
    } catch (e) {
      // 想定外の誤り。記録は書き込む前に確かめているので、今の記録はそのまま
      debugPrint('記録の読み込みに失敗: $e');
      fail('ファイルを処理できませんでした');
    }
  }

  Widget _menu() => PopupMenuButton<VoidCallback>(
    icon: const Icon(Icons.menu),
    iconSize: 28,
    style: IconButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.surface,
      minimumSize: const Size(48, 48),
    ),
    onSelected: (action) => action(),
    itemBuilder: (_) => [
      PopupMenuItem(
        value: _openAreaList,
        child: const ListTile(
          leading: Icon(Icons.location_city),
          title: Text('都市圏一覧'),
        ),
      ),
      PopupMenuItem(
        value: _openRouteList,
        child: const ListTile(leading: Icon(Icons.train), title: Text('路線一覧')),
      ),
      PopupMenuItem(
        value: _openStats,
        child: const ListTile(
          leading: Icon(Icons.bar_chart),
          title: Text('統計'),
        ),
      ),
      PopupMenuItem(
        value: _openSettings,
        child: const ListTile(leading: Icon(Icons.settings), title: Text('設定')),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: _export,
        child: const ListTile(
          leading: Icon(Icons.upload_file),
          title: Text('記録を書き出す'),
        ),
      ),
      PopupMenuItem(
        value: _import,
        child: const ListTile(
          leading: Icon(Icons.download),
          title: Text('記録を読み込む'),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      // キーボードが出ても地図の大きさを変えない（範囲合わせがずれるため）
      resizeToAvoidBottomInset: false,
      body: FutureBuilder(
        future: _setup,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('地図データを読み込めませんでした\n${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final safe = MediaQuery.paddingOf(context);
          return Stack(
            children: [
              MapLibreMap(
                styleString: snap.data!,
                // SurfaceView（既定）は、スリープで地図の仮想ディスプレイが作り直されたあと描き直されず、
                // 真っ黒のままになることがある（Issue #5）。TextureView なら最後の絵が描き直される
                androidView: const AndroidMapView(
                  surface: AndroidMapSurface.textureView,
                ),
                initialCameraPosition: const CameraPosition(
                  target: LatLng(37.5, 137.5),
                  zoom: 4.3,
                ),
                onMapCreated: (c) => _controller = c,
                onStyleLoadedCallback: () {
                  _styleLoaded = true;
                  if (Perf.enabled) debugPrint('perf: style loaded');
                  _controller?.moveCamera(
                    CameraUpdate.newLatLngBounds(
                      _japan,
                      left: 40,
                      top: 40,
                      right: 40,
                      bottom: 40,
                    ),
                  );
                },
                onMapClick: (p, _) => _onMapClick(p),
                rotateGesturesEnabled: false,
                tiltGesturesEnabled: false,
              ),
              // 端末のステータスバー・ナビゲーションバーと重ならない位置に置く
              // （重なると上端のタップがシステム側に取られて反応が悪くなる）
              Positioned(
                left: 8,
                top: safe.top + 8,
                child: _Legend(mode: _mode, overlays: _overlaysFor(_mode)),
              ),
              Positioned(
                right: 12,
                top: safe.top + 8,
                child: Row(
                  children: [
                    SegmentedButton<MapMode>(
                      style: SegmentedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        minimumSize: const Size(0, 48),
                      ),
                      // 3つ並べると幅が足りないので、アイコンは付けない
                      segments: const [
                        ButtonSegment(
                          value: MapMode.prefectures,
                          label: Text('都道府県'),
                        ),
                        ButtonSegment(value: MapMode.areas, label: Text('都市圏')),
                        ButtonSegment(value: MapMode.rail, label: Text('鉄道')),
                      ],
                      selected: {_mode},
                      onSelectionChanged: (v) {
                        setState(() => _mode = v.first);
                        _railSheet?.close();
                        _applyMode();
                      },
                      showSelectedIcon: false,
                    ),
                    const SizedBox(width: 8),
                    _menu(),
                  ],
                ),
              ),
              Positioned(
                right: 16,
                bottom: safe.bottom + 24,
                child: FloatingActionButton.extended(
                  heroTag: 'list',
                  onPressed: switch (_mode) {
                    MapMode.prefectures => _openPrefectureList,
                    MapMode.areas => _openAreaList,
                    MapMode.rail => _openRouteList,
                  },
                  icon: const Icon(Icons.list),
                  label: Text(switch (_mode) {
                    MapMode.prefectures => '都道府県一覧',
                    MapMode.areas => '都市圏一覧',
                    MapMode.rail => '路線一覧',
                  }),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.mode, required this.overlays});

  /// 都道府県モードでは段階の表示名が違う。鉄道モードでは地域を塗らないので、線の凡例だけを出す
  final MapMode mode;

  /// 重ねている線。重ねていない線の凡例は出さない
  final Set<MapOverlay> overlays;

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String label, {bool line = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 16, height: line ? 3 : 12, color: color),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (mode != MapMode.rail) ...[
              for (final s in VisitStatus.values.reversed)
                item(
                  s.color,
                  s.labelFor(prefecture: mode == MapMode.prefectures),
                ),
              item(VisitStatus.unvisitedColor, VisitStatus.unvisitedLabel),
              if (overlays.isNotEmpty) const Divider(height: 8),
            ],
            if (overlays.contains(MapOverlay.rail)) ...[
              item(const Color(0xFFD62728), '乗車済み', line: true),
              item(const Color(0xFF1E88E5), '未乗', line: true),
              item(const Color(0xFF7E57C2), '廃線', line: true),
            ],
          ],
        ),
      ),
    );
  }
}

/// 地域（都道府県・都市圏）の詳細と踏破記録の編集
class RegionSheet extends StatelessWidget {
  const RegionSheet({super.key, required this.region, required this.store});

  final Region region;
  final RecordsStore store;

  String get _areaId => region.id;
  bool get _prefecture => region is PrefectureInfo;

  Future<void> _editMemo(BuildContext context) async {
    final controller = TextEditingController(text: store.area(_areaId).memo);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('メモ'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          decoration: const InputDecoration(hintText: '例: 要再訪'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result != null) await store.setMemo(_areaId, result);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final rec = store.area(_areaId);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(region.displayName, style: t.headlineSmall),
              const SizedBox(height: 4),
              Text(region.summary, style: t.bodyMedium),
              if (region.detail case final detail?)
                Text(detail, style: t.bodySmall),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // 段階は1つだけ選ぶ。選んでいる段階をもう一度押すと未踏に戻る
                  for (final s in VisitStatus.values)
                    ChoiceChip(
                      label: Text(s.labelFor(prefecture: _prefecture)),
                      selected: rec.top == s,
                      selectedColor: s.color.withValues(alpha: 0.35),
                      onSelected: (_) =>
                          store.setStatus(_areaId, rec.top == s ? null : s),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '地図の色: ${rec.top?.labelFor(prefecture: _prefecture) ?? VisitStatus.unvisitedLabel}',
                    style: t.bodySmall,
                  ),
                  const Spacer(),
                  if (store.canUndo)
                    TextButton.icon(
                      onPressed: store.undo,
                      icon: const Icon(Icons.undo),
                      label: const Text('元に戻す'),
                    ),
                ],
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.notes),
                title: Text(rec.memo.isEmpty ? 'メモなし' : rec.memo),
                trailing: const Icon(Icons.edit),
                onTap: () => _editMemo(context),
              ),
            ],
          ),
        );
      },
    );
  }
}
