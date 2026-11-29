import 'dart:developer' show Timeline;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// 性能の計測（profile 版だけで働く。リリース版・debug 版では何もしない）。
///
/// 結果は logcat に `perf:` で始まる行として出す（`adb logcat -s flutter`）。
/// あわせて DevTools の timeline にも同じ名前で出る。
class Perf {
  static const enabled = kProfileMode;

  /// [body] にかかった時間を記録する
  static Future<T> measure<T>(String name, Future<T> Function() body) async {
    if (!enabled) return body();
    final sw = Stopwatch()..start();
    try {
      return await body();
    } finally {
      debugPrint('perf: $name ${sw.elapsedMilliseconds}ms');
    }
  }

  /// [body]（同期の処理）にかかった時間を記録する
  static T measureSync<T>(String name, T Function() body) {
    if (!enabled) return body();
    final sw = Stopwatch()..start();
    try {
      return Timeline.timeSync(name, body);
    } finally {
      debugPrint(
        'perf: $name ${(sw.elapsedMicroseconds / 1000).toStringAsFixed(1)}ms',
      );
    }
  }

  /// 1コマごとの時間を集め、[every] コマごとに集計を出す
  /// （build＝Dart 側の組み立て、raster＝描画。60Hz なら 16.7ms を超えるとコマ落ち）
  static void watchFrames({int every = 120}) {
    if (!enabled) return;
    final build = <int>[], raster = <int>[];
    SchedulerBinding.instance.addTimingsCallback((List<FrameTiming> ts) {
      for (final t in ts) {
        build.add(t.buildDuration.inMicroseconds);
        raster.add(t.rasterDuration.inMicroseconds);
        // 目に見えて引っかかるコマは、その場で出す
        if (t.totalSpan.inMilliseconds > 50) {
          debugPrint(
            'perf: slow frame build=${t.buildDuration.inMilliseconds}ms '
            'raster=${t.rasterDuration.inMilliseconds}ms '
            'total=${t.totalSpan.inMilliseconds}ms',
          );
        }
      }
      if (build.length < every) return;
      debugPrint(
        'perf: frames ${_summary('build', build)} ${_summary('raster', raster)}',
      );
      build.clear();
      raster.clear();
    });
  }

  static String _summary(String name, List<int> us) {
    final s = [...us]..sort();
    String ms(int v) => (v / 1000).toStringAsFixed(1);
    final p90 = s[(s.length * 0.9).floor().clamp(0, s.length - 1)];
    final over = s.where((v) => v > 16667).length;
    return '$name n=${s.length} p50=${ms(s[s.length ~/ 2])} p90=${ms(p90)} '
        'max=${ms(s.last)}ms >16.7ms=$over';
  }
}
