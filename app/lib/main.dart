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
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1B5E9E)),
      home: const MapScreen(),
    );
  }
}
