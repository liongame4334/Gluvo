import 'package:flutter/material.dart';

import 'algorithm.dart';
import 'sensor_service.dart';
import 'store.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final settings = AppSettings.instance;
  late final urlCtl = TextEditingController(text: settings.nsUrl);
  late final secretCtl = TextEditingController(text: settings.nsSecret);
  bool hideSecret = true;
  late final sensCtl =
      TextEditingController(text: settings.sensitivity.toStringAsFixed(2));

  void _saveSensitivity() {
    final v = double.tryParse(sensCtl.text.trim().replaceAll(',', '.'));
    if (v == null || v < 0.8 || v > 2.5) {
      sensCtl.text = settings.sensitivity.toStringAsFixed(2);
      return;
    }
    if (v == settings.sensitivity) return;
    settings.setSensitivity(v);
    Algorithm.instance.recompute();
  }

  @override
  void dispose() {
    urlCtl.dispose();
    secretCtl.dispose();
    sensCtl.dispose();
    super.dispose();
  }

  String _time(DateTime? t) =>
      t == null ? '-' : t.toString().substring(0, 16);

  @override
  Widget build(BuildContext context) {
    final service = SensorService.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([settings, service, Algorithm.instance]),
      builder: (context, _) => ListView(padding: const EdgeInsets.all(12), children: [
        Text('Ayarlar', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        SwitchListTile(
          title: const Text('Açık mod'),
          value: settings.themeMode == ThemeMode.light,
          onChanged: settings.setLight,
        ),
        ListTile(
          title: const Text('Birim'),
          trailing: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('mg/dL')),
              ButtonSegment(value: false, label: Text('mmol/L')),
            ],
            selected: {settings.useMgdl},
            onSelectionChanged: (s) => settings.setMgdl(s.first),
          ),
        ),
        const Divider(),
        Text('Algoritma', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: [
            const ButtonSegment(value: false, label: Text('Ham veri')),
            ButtonSegment(
                value: true,
                enabled: Algorithm.instance.available,
                label: const Text('Sibionics orijinal')),
          ],
          selected: {Algorithm.instance.active},
          onSelectionChanged: (s) {
            settings.setOriginal(s.first);
            Algorithm.instance.update();
          },
        ),
        if (!Algorithm.instance.available)
          const Text('Algoritma kütüphanesi bu derlemede yüklenemedi.'),
        if (Algorithm.instance.busy)
          Text('Hesaplanıyor: ${Algorithm.instance.done} / ${Algorithm.instance.total}'),
        const SizedBox(height: 8),
        Focus(
          onFocusChange: (has) {
            if (!has) _saveSensitivity();
          },
          child: TextField(
            controller: sensCtl,
            keyboardType: TextInputType.text,
            onSubmitted: (_) => _saveSensitivity(),
            decoration: const InputDecoration(
              labelText: 'Sensör hassasiyeti (0.80 - 2.50)',
              helperText: 'Emin değilseniz 1.58 kalsın',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const Divider(),
        Text('Nightscout', style: Theme.of(context).textTheme.titleLarge),
        SwitchListTile(
          title: const Text("Nightscout'a yükle (sadece son 20 dk)"),
          value: settings.nsEnabled,
          onChanged: (v) => settings.setNightscout(enabled: v),
        ),
        TextField(
          controller: urlCtl,
          keyboardType: TextInputType.url,
          autocorrect: false,
          onChanged: (v) => settings.setNightscout(url: v),
          decoration: const InputDecoration(
            labelText: 'Nightscout adresi (https://...)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: secretCtl,
          obscureText: hideSecret,
          autocorrect: false,
          onChanged: (v) => settings.setNightscout(secret: v),
          decoration: InputDecoration(
            labelText: 'API_SECRET',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(hideSecret ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => hideSecret = !hideSecret),
            ),
          ),
        ),
        ListTile(
          title: const Text('Durum'),
          subtitle: Text('Son deneme: ${_time(service.nsLastAttempt)}\n'
              'Son başarılı: ${_time(service.nsLastSuccess)}'
              '${service.nsLastError.isEmpty ? '' : '\nHata: ${service.nsLastError}'}'),
        ),
      ]),
    );
  }
}
