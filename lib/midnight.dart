import 'package:flutter/material.dart';
import 'l10n.dart';

/// İkinci tema: "Gece Mavisi".
const _bg = Color(0xFF0B1220), _card = Color(0xFF162133);
const _line = Color(0xFF2A3A52), _blue = Color(0xFF3B82F6), _muted = Color(0xFF94A3B8);

ThemeData midnightTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: _blue, brightness: Brightness.dark).copyWith(
    primary: _blue, onPrimary: Colors.white,
    primaryContainer: const Color(0xFF1E3A6E), onPrimaryContainer: Colors.white,
    surface: _bg, surfaceContainer: const Color(0xFF111B2C),
    surfaceContainerHigh: _card, surfaceContainerHighest: _card,
    onSurfaceVariant: _muted, outlineVariant: _line,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: _bg,
    appBarTheme: const AppBarTheme(backgroundColor: _bg),
    cardTheme: CardThemeData(
      color: _card,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18), side: const BorderSide(color: _line)),
    ),
    dividerTheme: const DividerThemeData(color: _line),
    navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: _bg, indicatorColor: Color(0xFF172A4D)),
  );
}

Widget midnightHeader(bool connected, VoidCallback onAdd) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(children: [
        ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset('assets/icon/AppIcon.png', width: 48, height: 48)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Gluvo', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            Row(children: [
              Icon(Icons.circle, size: 10, color: connected ? Colors.green : Colors.redAccent),
              const SizedBox(width: 6),
              const Text('Sibionics', style: TextStyle(color: _muted)),
            ]),
          ]),
        ),
        IconButton.outlined(
            onPressed: onAdd, tooltip: tr('Ekle'), icon: const Icon(Icons.add, color: _blue)),
      ]),
    );

class MidnightCard extends StatelessWidget {
  final String value, unit, source, avg, day, sensor, tir;
  final double? angle; // null: veri eski, ok gösterilmez
  final double progress;
  const MidnightCard(
      {super.key, required this.value, required this.unit, required this.source,
      required this.avg, required this.day, required this.sensor, required this.tir,
      required this.angle, required this.progress});

  Widget _row(String label, String v) => Row(children: [
        Text(label, style: const TextStyle(color: _muted)),
        const Spacer(),
        Text(v, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ]);

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(
              flex: 6,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(value,
                          style: TextStyle(
                              fontSize: 68,
                              fontWeight: FontWeight.w800,
                              color: angle == null ? _muted : Colors.white)),
                    ),
                  ),
                  if (angle != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Transform.rotate(
                          angle: angle! * 3.14159265 / 180,
                          child: const Icon(Icons.arrow_forward, size: 40, color: _blue)),
                    ),
                ]),
                Text(unit, style: const TextStyle(color: _muted, fontSize: 16)),
                const SizedBox(height: 8),
                Text(source, style: const TextStyle(color: _muted, fontSize: 12)),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              flex: 5,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _row(tr('Ortalama'), avg),
                const Divider(),
                _row(tr('Sensör'), day),
                const SizedBox(height: 4),
                LinearProgressIndicator(value: progress, color: _blue, backgroundColor: _line),
                Text(sensor,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 12)),
                const Divider(),
                _row('TIR', tir),
              ]),
            ),
          ]),
        ),
      );
}
