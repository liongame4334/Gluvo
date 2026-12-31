import 'package:flutter/material.dart';

import 'l10n.dart';
import 'midnight.dart';
import 'store.dart';

/// Tema seçimi. Kurulum sihirbazı ve Görünüm sayfası aynı bileşeni kullanır.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: AppSettings.instance, builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final s = AppSettings.instance;
    final accent = AppSettings.colors[s.colorIndex];
    final light = s.themeMode == ThemeMode.light ||
        (s.themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.light);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: _Preview(
            name: tr('Klasik'),
            selected: !s.midnight,
            onTap: () => s.setBool('midnight', false),
            background: light ? const Color(0xFFF4F4F6) : const Color(0xFF101114),
            card: light ? const Color(0xFFE4E4E8) : const Color(0xFF26282D),
            accent: accent,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _Preview(
            name: 'Kinetix',
            selected: s.midnight,
            onTap: () => s.setBool('midnight', true),
            background: midnightBg,
            card: midnightCardColor,
            accent: midnightBlue,
          ),
        ),
      ]),
      // Gece Mavisi her zaman koyudur; yalnızca rengi değişir.
      if (!s.midnight) ...[
        const SizedBox(height: 16),
        SegmentedButton<ThemeMode>(
          segments: [
            ButtonSegment(value: ThemeMode.dark, label: Text(tr('Koyu'))),
            ButtonSegment(value: ThemeMode.light, label: Text(tr('Açık'))),
            ButtonSegment(value: ThemeMode.system, label: Text(tr('Sistem'))),
          ],
          selected: {s.themeMode},
          onSelectionChanged: (v) => s.setTheme(v.first),
        ),
      ],
      ListTile(title: Text(tr('Uygulama rengi'))),
      Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
        for (var i = 0; i < AppSettings.colors.length; i++)
          InkWell(
            onTap: () => s.midnight ? s.setNumber('midnight_color', i) : s.setColor(i),
            child: CircleAvatar(
              backgroundColor: AppSettings.colors[i],
              child: (s.midnight ? s.midnightColorIndex : s.colorIndex) == i
                  ? const Icon(Icons.check, color: Colors.white)
                  : null,
            ),
          ),
      ]),
    ]);
  }
}

/// Temanın küçük bir ekran taslağı.
class _Preview extends StatelessWidget {
  final String name;
  final bool selected;
  final VoidCallback onTap;
  final Color background, card, accent;
  const _Preview(
      {required this.name,
      required this.selected,
      required this.onTap,
      required this.background,
      required this.card,
      required this.accent});

  Widget _block(double height, {Color? color, double? width}) => Container(
        height: height,
        width: width,
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
            color: color ?? card, borderRadius: BorderRadius.circular(6)),
      );

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: name,
        child: GestureDetector(
          onTap: onTap,
          child: Column(children: [
            Container(
              height: 170,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    width: 3,
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outlineVariant),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Align(
                    alignment: Alignment.centerLeft,
                    child: _block(10, color: accent, width: 40)),
                _block(46),
                _block(54),
                const Spacer(),
                Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                  for (var i = 0; i < 4; i++)
                    Icon(Icons.circle,
                        size: 10, color: i == 1 ? accent : accent.withAlpha(70)),
                ]),
              ]),
            ),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, size: 18),
              const SizedBox(width: 6),
              Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
            ]),
          ]),
        ),
      );
}
