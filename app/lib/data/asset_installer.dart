import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// アプリに同梱した地図データ（PMTiles）を、MapLibre が読めるようにファイルとして書き出す。
///
/// MapLibre Native は `pmtiles://file://...` の形でローカルファイルを読む。アセットのままでは
/// 読めないため、初回起動時（またはアセットが更新されたとき）にアプリ用ディレクトリへコピーする。
class AssetInstaller {
  static const _assetDir = 'assets/data';

  /// [name] のアセットを書き出し、そのファイルのパスを返す。
  static Future<String> install(String name) async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/$name');
    final data = await rootBundle.load('$_assetDir/$name');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (!await _sameContent(file, bytes)) {
      await file.writeAsBytes(bytes, flush: true);
    }
    return file.path;
  }

  /// 書き出し済みのファイルがアセットと同じ内容か（大きさが同じでも中身が変わることがあるので比べる）
  static Future<bool> _sameContent(File file, Uint8List bytes) async {
    if (!await file.exists() || await file.length() != bytes.length) {
      return false;
    }
    final current = await file.readAsBytes();
    for (var i = 0; i < bytes.length; i++) {
      if (current[i] != bytes[i]) return false;
    }
    return true;
  }
}
