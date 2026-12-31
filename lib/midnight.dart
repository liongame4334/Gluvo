import 'package:flutter/material.dart';
import 'app_icon.dart';
import 'l10n.dart';
import 'motion.dart';
import 'store.dart';

/// İkinci tema: "Gece Mavisi".
/// Temanın renkleri seçilen renge göre döner. Mavi seçiliyken ilk tasarımla aynıdır.
Color _tint(int base) {
  final s = AppSettings.instance;
  final shift = HSLColor.fromColor(AppSettings.colors[s.midnightColorIndex]).hue -
      HSLColor.fromColor(Colors.blue).hue;
  final hsl = HSLColor.fromColor(Color(base));
  return hsl.withHue((hsl.hue + shift + 360) % 360).toColor();
}

Color get _bg => _tint(0xFF0B1220);
Color get _card => _tint(0xFF162133);
Color get _line => _tint(0xFF2A3A52);
Color get _blue => _tint(0xFF3B82F6);
const _muted = Color(0xFF94A3B8);

Color get midnightBg => _bg;
Color get midnightCardColor => _card;
Color get midnightLine => _line;
Color get midnightBlue => _blue;
const midnightMuted = _muted;
const midnightHigh = Color(0xFFFBBF24), midnightInRange = Color(0xFF93B4FF);
const midnightLow = Color(0xFFEF4444), midnightGood = Color(0xFF10B981);
const midnightVeryHigh = Color(0xFFF97316), midnightVeryLow = Color(0xFFB91C1C);

ThemeData midnightTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: _blue, brightness: Brightness.dark).copyWith(
    primary: _blue, onPrimary: Colors.white,
    primaryContainer: _tint(0xFF1E3A6E), onPrimaryContainer: Colors.white,
    surface: _bg, surfaceContainer: _tint(0xFF111B2C),
    surfaceContainerHigh: _card, surfaceContainerHighest: _card,
    onSurfaceVariant: _muted, outlineVariant: _line,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: _bg,
    appBarTheme: AppBarTheme(backgroundColor: _bg),
    cardTheme: CardThemeData(
      color: _card,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18), side: BorderSide(color: _line)),
    ),
    dividerTheme: DividerThemeData(color: _line),
    navigationBarTheme: NavigationBarThemeData(
        backgroundColor: _bg, indicatorColor: _tint(0xFF172A4D)),
  );
}

/// Ana ekranın arka planı: üstte hafif mavi, aşağı doğru zemin rengine döner.
class MidnightBackground extends StatelessWidget {
  final Widget child;
  const MidnightBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_tint(0xFF12213D), _tint(0xFF0F1A2F), _bg],
            stops: [0.0, 0.5, 1.0],
          ),
        ),
        child: DecoratedBox(
          // Sol üstten yayılan yumuşak mavi ışık.
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(-0.7, -0.85),
              radius: 1.2,
              colors: [_blue.withAlpha(38), _blue.withAlpha(0)],
            ),
          ),
          child: child,
        ),
      );
}

/// Sekmelerin ortak başlığı: simge, ad, alt yazı ve isteğe bağlı + düğmesi.
class MidnightHeader extends StatelessWidget {
  final String subtitle;
  final bool connected;
  final VoidCallback onAdd;
  final String? addTooltip;
  const MidnightHeader(
      {super.key,
      required this.subtitle,
      required this.connected,
      required this.onAdd,
      this.addTooltip});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: _line))),
        child: Row(children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(appIconAsset, width: 48, height: 48)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Gluvo', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              Row(children: [
                Pulse(
                    active: connected,
                    child: Icon(Icons.circle,
                        size: 10, color: connected ? midnightGood : midnightLow)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted)),
                ),
              ]),
            ]),
          ),
          IconButton.outlined(
              onPressed: onAdd,
              tooltip: addTooltip ?? tr('Ekle'),
              icon: Icon(Icons.add, color: _blue)),
        ]),
      );
}

/// Tek çerçeve içinde yan yana seçenekler.
class MidnightSegments extends StatelessWidget {
  final List<(Widget, bool, VoidCallback)> items;
  const MidnightSegments(this.items, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: _card,
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          for (final (label, selected, onTap) in items)
            Expanded(
              child: AnimatedContainer(
                duration: motion(context, 260),
                decoration: BoxDecoration(
                  color: selected ? _blue : _blue.withAlpha(0),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Material(type: MaterialType.transparency, child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onTap,
                  child: SizedBox(
                    height: 38,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Center(
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: selected ? Colors.white : _muted),
                          child: IconTheme.merge(
                            data: IconThemeData(
                                size: 20, color: selected ? Colors.white : _muted),
                            child: FittedBox(fit: BoxFit.scaleDown, child: label),
                          ),
                        ),
                      ),
                    ),
                  ),
                )),
              ),
            ),
        ]),
      );
}

/// Grafiğin altındaki küçük bilgi hapı.
class MidnightPill extends StatelessWidget {
  final String label, value;
  const MidnightPill(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: _card,
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: '$label: ', style: const TextStyle(color: _muted)),
          TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ])),
      );
}

/// "BAŞLIK ────" biçiminde bölüm adı.
class MidnightSection extends StatelessWidget {
  final String title;
  const MidnightSection(this.title, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Row(children: [
          Text(title,
              style: const TextStyle(
                  color: _muted, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
          const SizedBox(width: 12),
          const Expanded(child: Divider(height: 1)),
        ]),
      );
}

/// Seçili sekmesi üstten mavi çizgiyle gösterilen alt menü.
class MidnightNavBar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelected;
  final List<(IconData, String)> items;
  const MidnightNavBar(
      {super.key, required this.selected, required this.onSelected, required this.items});

  @override
  Widget build(BuildContext context) => Material(
        color: _bg,
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: _line))),
          child: SafeArea(
            top: false,
            child: Row(children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    child: InkWell(
                      onTap: () => onSelected(i),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        AnimatedContainer(
                            duration: motion(context),
                            height: 3,
                            margin: const EdgeInsets.symmetric(horizontal: 12),
                            color: i == selected ? _blue : _blue.withAlpha(0)),
                        const SizedBox(height: 8),
                        TabIcon(i,
                            selected: i == selected,
                            child: Icon(items[i].$1,
                                size: 28, color: i == selected ? _blue : _muted)),
                        const SizedBox(height: 2),
                        Text(items[i].$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, color: i == selected ? _blue : _muted)),
                        const SizedBox(height: 6),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
}

class MidnightCard extends StatelessWidget {
  final String value, unit, source, age, trend, avg, day, sensor, tir, status;
  final double? angle; // null: veri eski, ok gösterilmez
  final double progress;
  const MidnightCard(
      {super.key, required this.value, required this.unit, required this.source,
      required this.age, required this.trend, required this.avg, required this.day,
      required this.sensor, required this.tir, required this.status,
      required this.angle, required this.progress});

  Widget _row(String label, String v) => Row(children: [
        Expanded(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted)),
        ),
        const SizedBox(width: 6),
        Text(v, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ]);

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                flex: 6,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: SizedBox(
                        height: 80,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Swap(value,
                              child: Text(value,
                                  style: TextStyle(
                                      fontSize: 68,
                                      fontWeight: FontWeight.w800,
                                      color: angle == null ? _muted : Colors.white))),
                        ),
                      ),
                    ),
                    if (angle != null)
                      SizedBox(
                        width: 58,
                        child: Column(children: [
                          AnimatedRotation(
                              turns: angle! / 360,
                              duration: motion(context, 500),
                              curve: Curves.easeOutBack,
                              child: Icon(Icons.arrow_forward, size: 40, color: _blue)),
                          FittedBox(
                              child: Text(trend, style: TextStyle(color: _blue))),
                        ]),
                      ),
                  ]),
                  Text('$unit • $age', style: const TextStyle(color: _muted, fontSize: 14)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                        color: _line.withAlpha(150), borderRadius: BorderRadius.circular(8)),
                    child: Text(source, style: const TextStyle(color: _muted, fontSize: 12)),
                  ),
                ]),
              ),
              VerticalDivider(width: 24, color: _line),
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
                  Text(status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 12)),
                ]),
              ),
            ]),
          ),
        ),
      );
}
