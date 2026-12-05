import 'package:material_ui/material_ui.dart';

import 'map/map_screen.dart';
import 'perf.dart';

void main() {
  runApp(const TabiToSakeApp());
  Perf.watchFrames();
}

class TabiToSakeApp extends StatelessWidget {
  const TabiToSakeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '旅と酒。',
      // 日付の選択（乗車日）などの標準の画面を日本語にする
      locale: const Locale('ja'),
      supportedLocales: const [Locale('ja')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1B5E9E)),
      home: const MapScreen(),
    );
  }
}
