import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'alerts.dart';
import 'l10n.dart';
import 'live_activity.dart';
import 'scan_page.dart';
import 'sensor_service.dart';
import 'settings_page.dart' show languages;
import 'store.dart';
import 'theme_picker.dart';

/// İlk açılışta gösterilen kurulum sihirbazı. Her seçim anında kaydedilir.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});
  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const last = 5;
  final s = AppSettings.instance;
  final service = SensorService.instance;
  late final urlCtl = TextEditingController(text: s.nsUrl);
  late final secretCtl = TextEditingController(text: s.nsSecret);
  int step = 0;
  bool testing = false;
  String testResult = '';

  @override
  void dispose() {
    urlCtl.dispose();
    secretCtl.dispose();
    super.dispose();
  }

  void _go(int to) {
    FocusScope.of(context).unfocus();
    setState(() => step = to);
  }

  void _finish() {
    final nav = Navigator.of(context);
    final opened = nav.canPop(); // Ayarlar'dan açıldıysa geri dön.
    s.setBool('onboarding_done', true);
    if (opened) nav.pop();
  }

  Future<void> _alarm(String key, bool v) async {
    if (v && !await Alerts.instance.requestPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('Bildirim izni yok. iPhone Ayarlar → Bildirimler\'den açın.'))));
      }
      return;
    }
    s.setBool(key, v);
  }

  Future<void> _test() async {
    setState(() {
      testing = true;
      testResult = '';
    });
    final error = await service.testNightscout();
    if (!mounted) return;
    setState(() {
      testing = false;
      testResult = error ?? tr('Bağlantı başarılı');
    });
  }

  Future<void> _pickSensor() async {
    final result = await Navigator.push<ScanResult>(
        context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (result == null) return;
    final name = result.device.platformName.isNotEmpty
        ? result.device.platformName
        : result.advertisementData.advName;
    await service.connectTo(result.device, name);
  }

  Widget _head(IconData icon, String title, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(children: [
          Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center),
        ]),
      );

  List<Widget> _page() {
    switch (step) {
      case 0:
        return [
          _head(Icons.water_drop, tr('Gluvo\'ya hoş geldin'),
              tr('Birkaç adımda uygulamayı hazırlayalım. Her şeyi sonradan Ayarlar\'dan değiştirebilirsin.')),
          for (final e in languages.entries)
            RadioListTile<String>(
              title: Text(e.value),
              value: e.key,
              groupValue: s.lang,
              onChanged: (v) => s.setLang(v!),
            ),
        ];
      case 1:
        return [
          _head(Icons.palette, tr('Tema seç'),
              tr('Seçtiğin görünüm hemen uygulanır. Sonradan Ayarlar → Görünüm\'den değiştirebilirsin.')),
          const ThemePicker(),
        ];
      case 2:
        return [
          _head(Icons.straighten, tr('Birim ve hedef aralığı'),
              tr('TIR, grafikteki yeşil bant ve renkler bu aralığa göre değişir.')),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('mg/dL')),
              ButtonSegment(value: false, label: Text('mmol/L')),
            ],
            selected: {s.useMgdl},
            onSelectionChanged: (v) => s.setMgdl(v.first),
          ),
          const SizedBox(height: 20),
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            for (final (low, high) in [(70.0, 180.0), (70.0, 140.0), (65.0, 162.0)])
              ChoiceChip(
                label: Text('${s.formatMgdl(low)} - ${s.formatMgdl(high)}'),
                selected: s.targetLow == low && s.targetHigh == high,
                onSelected: (_) {
                  s.setTargets(low, high);
                  LiveActivity.update();
                },
              ),
          ]),
        ];
      case 3:
        return [
          _head(Icons.alarm, tr('Alarmlar'),
              tr('Bu alarmlara tek başına güvenmeyin. iPhone sessizde veya Odak/Uyku modundaysa ses çıkmayabilir. Uygulama kapatılırsa düşük/yüksek alarmı gelmez.')),
          SwitchListTile(
            title: Text(tr('Düşük şeker alarmı')),
            subtitle: Text('${s.formatMgdl(s.lowLimit)} ${s.unit}'),
            value: s.lowAlarm,
            onChanged: (v) => _alarm('low_alarm', v),
          ),
          SwitchListTile(
            title: Text(tr('Yüksek şeker alarmı')),
            subtitle: Text('${s.formatMgdl(s.highLimit)} ${s.unit}'),
            value: s.highAlarm,
            onChanged: (v) => _alarm('high_alarm', v),
          ),
          SwitchListTile(
            title: Text(tr('Veri kesilme alarmı')),
            subtitle: Text(tr('İlk yeni veriden sonra devreye girer')),
            value: s.signalAlarm,
            onChanged: (v) => _alarm('signal_alarm', v),
          ),
        ];
      case 4:
        return [
          _head(Icons.cloud_upload, 'Nightscout',
              tr('Kullanmıyorsan bu adımı boş bırakıp geçebilirsin.')),
          SwitchListTile(
            title: Text(tr('Etkin')),
            value: s.nsEnabled,
            onChanged: (v) => s.setNightscout(enabled: v),
          ),
          TextField(
            controller: urlCtl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: (v) => s.setNightscout(url: v),
            decoration: InputDecoration(
              labelText: tr('Nightscout URL\'si'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: secretCtl,
            obscureText: true,
            autocorrect: false,
            onChanged: (v) => s.setNightscout(secret: v),
            decoration: InputDecoration(
              labelText: tr('API sırrı'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: testing ? null : _test,
            icon: const Icon(Icons.network_check),
            label: Text(testing ? tr('Deneniyor...') : tr('Bağlantıyı test et')),
          ),
          if (testResult.isNotEmpty)
            Padding(
                padding: const EdgeInsets.all(8),
                child: Text(testResult, textAlign: TextAlign.center)),
        ];
      default:
        return [
          _head(Icons.sensors, tr('Sensörü bağla'),
              tr('Bluetooth\'u aç ve telefonu sensöre yaklaştır. İstersen bunu daha sonra Sensör sekmesinden de yapabilirsin.')),
          if (service.hasSensor)
            ListTile(
              leading: const Icon(Icons.check_circle, color: Colors.green),
              title: Text(service.sensorName),
              subtitle: Text(service.link == LinkState.connected
                  ? tr('Bağlı')
                  : tr('Bağlanıyor...')),
            )
          else
            FilledButton.tonalIcon(
              onPressed: _pickSensor,
              icon: const Icon(Icons.add),
              label: Text(tr('Sensör ekle')),
            ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([s, service]),
      builder: (context, _) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            LinearProgressIndicator(value: (step + 1) / (last + 1)),
            Expanded(
              child: ListView(
                  key: ValueKey(step),
                  padding: const EdgeInsets.all(20),
                  children: _page()),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                if (step > 0)
                  TextButton(onPressed: () => _go(step - 1), child: Text(tr('Geri'))),
                const Spacer(),
                FilledButton(
                  onPressed: step == last ? _finish : () => _go(step + 1),
                  child: Text(step == last ? tr('Bitir') : tr('İleri')),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
