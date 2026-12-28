import 'package:flutter/material.dart';

import 'calibration_page.dart';
import 'chart.dart';
import 'insulin.dart';
import 'sensor_service.dart';
import 'store.dart';

/// Ana ekrandaki + tuşunun menüsü. [at] verilirse giriş o saate yapılır.
Future<void> showEntrySheet(BuildContext context,
    {DateTime? at, VoidCallback? onNote}) async {
  // Kalibrasyon güncel sensör değeriyle yapılır.
  final canCalibrate = SensorService.instance.hasSensor &&
      (at == null || DateTime.now().difference(at).inMinutes <= 5);
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.vaccines),
          title: const Text('İnsülin gir'),
          onTap: () => Navigator.pop(c, 'insulin'),
        ),
        if (canCalibrate)
          ListTile(
            leading: const Icon(Icons.bloodtype),
            title: const Text('Kalibrasyon (parmaktan ölçüm)'),
            onTap: () => Navigator.pop(c, 'cal'),
          ),
        if (onNote != null)
          ListTile(
            leading: const Icon(Icons.edit_note),
            title: const Text('Not ekle'),
            onTap: () => Navigator.pop(c, 'note'),
          ),
        ListTile(
          leading: const Icon(Icons.list),
          title: const Text('Girilen kayıtlar / sil'),
          onTap: () => Navigator.pop(c, 'list'),
        ),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case 'insulin':
      await _addInsulin(context, at);
      break;
    case 'cal':
      await const CalibrationPage().add(context);
      break;
    case 'note':
      onNote?.call();
      break;
    case 'list':
      await Navigator.push(
          context, MaterialPageRoute(builder: (_) => const EntriesPage()));
      break;
  }
}

Future<void> _addInsulin(BuildContext context, DateTime? at) async {
  final dose = await showDialog<Dose>(
    context: context,
    builder: (_) => _InsulinDialog(at: at),
  );
  if (dose == null || !context.mounted) return;

  // Çift giriş ve yazım hatasına karşı onay.
  final near = Insulin.instance.doses
      .where((d) => (d.timeMs - dose.timeMs).abs() < 15 * 60000)
      .toList();
  final warnings = [
    if (near.isNotEmpty)
      '${hm(near.last.time)} için zaten ${near.last.label} kayıtlı. Aynı dozu iki kez girmeyin.',
    if (dose.units > 30) '${dose.label} yüksek bir doz. Doğru yazdığınızdan emin olun.',
  ];
  if (warnings.isNotEmpty) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${dose.label} kaydedilsin mi?'),
        content: Text(warnings.join('\n\n')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kaydet')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
  }
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
      SnackBar(content: Text('${dose.label} kaydedildi • ${hm(dose.time)}')));
  await Insulin.instance.add(dose);
  final error = Insulin.instance.error;
  if (error != null) {
    messenger.showSnackBar(
        SnackBar(content: Text('$error. Daha sonra tekrar denenecek.')));
  }
}

class _InsulinDialog extends StatefulWidget {
  final DateTime? at;
  const _InsulinDialog({this.at});
  @override
  State<_InsulinDialog> createState() => _InsulinDialogState();
}

class _InsulinDialogState extends State<_InsulinDialog> {
  String input = '';
  String? error;
  int kind = 0;
  late DateTime time = widget.at ?? DateTime.now();

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(time));
    if (picked == null || !mounted) return;
    final now = DateTime.now();
    var t = DateTime(now.year, now.month, now.day, picked.hour, picked.minute);
    // İleri saat seçildiyse dünkü saat kastedilmiştir.
    if (t.isAfter(now)) {
      t = DateTime(now.year, now.month, now.day - 1, picked.hour, picked.minute);
    }
    setState(() => time = t);
  }

  void _submit() {
    final units = double.tryParse(input.trim().replaceAll(',', '.'));
    if (units == null || units <= 0 || units > 100) {
      setState(() => error = '0 ile 100 ünite arasında bir sayı girin');
      return;
    }
    Navigator.pop(context, Dose(time.millisecondsSinceEpoch, units, kind));
  }

  @override
  Widget build(BuildContext context) {
    final today = time.day == DateTime.now().day;
    return AlertDialog(
      title: const Text('İnsülin'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (v) => input = v,
            decoration: InputDecoration(
                labelText: 'Doz', suffixText: 'ünite', errorText: error),
          ),
          for (var i = 0; i < Dose.kinds.length; i++)
            RadioListTile<int>(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(Dose.kinds[i]),
              value: i,
              groupValue: kind,
              onChanged: (v) => setState(() => kind = v!),
            ),
          OutlinedButton.icon(
            onPressed: _pickTime,
            icon: const Icon(Icons.schedule),
            label: Text('${today ? 'Bugün' : 'Dün'} ${hm(time)}'),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: _submit, child: const Text('Kaydet')),
      ],
    );
  }
}

class EntriesPage extends StatelessWidget {
  const EntriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Girilen kayıtlar')),
      body: ListenableBuilder(
        listenable: Insulin.instance,
        builder: (context, _) {
          final doses = Insulin.instance.doses.reversed.toList();
          final ns = AppSettings.instance.nsEnabled;
          return ListView(children: [
            ListTile(
              leading: const Icon(Icons.bloodtype),
              title: const Text('Kalibrasyonlar'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const CalibrationPage())),
            ),
            const Divider(),
            if (Insulin.instance.error != null)
              ListTile(title: Text(Insulin.instance.error!)),
            if (doses.isEmpty) const ListTile(title: Text('İnsülin kaydı yok')),
            for (final d in doses)
              ListTile(
                leading: const Icon(Icons.vaccines),
                title: Text('${d.label}  •  ${Dose.kinds[d.kind]}'),
                subtitle: Text(
                    '${d.time.day}.${d.time.month}.${d.time.year} ${hm(d.time)}'
                    '${ns ? (d.synced ? ' • Nightscout ✓' : ' • gönderilmeyi bekliyor') : ''}'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Emin misiniz?'),
                        content: Text('${d.label} (${hm(d.time)}) kaydı silinecek.'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('Vazgeç')),
                          FilledButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Sil')),
                        ],
                      ),
                    );
                    if (ok == true) await Insulin.instance.remove(d);
                  },
                ),
              ),
          ]);
        },
      ),
    );
  }
}
