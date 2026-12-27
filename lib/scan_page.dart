import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'qr_identity.dart';
import 'qr_scan_page.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  List<ScanResult> results = [];
  StreamSubscription<List<ScanResult>>? sub;
  bool scanning = false;
  final qrCtl = TextEditingController();
  QrIdentity? identity;
  String qrMessage = '';
  String status = '';
  StreamSubscription<BluetoothAdapterState>? adapterSub;

  @override
  void initState() {
    super.initState();
    loadQr();
    sub = FlutterBluePlus.scanResults.listen((r) {
      final list = r.toList();
      if (mounted) setState(() => results = list);
    });
    adapterSub = FlutterBluePlus.adapterState.listen((st) {
      if (!mounted) return;
      if (st == BluetoothAdapterState.on) {
        if (!scanning) scan();
      } else if (st == BluetoothAdapterState.unauthorized) {
        setState(() => status =
            'BLUETOOTH İZNİ YOK. Ayarlar → Gizlilik ve Güvenlik → Bluetooth → Juggluco4iOS\'u aç.');
      } else if (st == BluetoothAdapterState.off) {
        setState(() => status = 'Bluetooth kapalı. Denetim Merkezi\'nden aç.');
      }
    });
  }

  Future<void> loadQr() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('qr_raw') ?? '';
    if (!mounted) return;
    setState(() {
      qrCtl.text = raw;
      identity = QrIdentity.parse(raw);
      qrMessage = raw.isEmpty ? '' : (identity == null ? 'Metin tanınmadı' : (identity!.serialOnly ? 'Seri no kabul edildi: ${identity!.shortView}' : 'Sensör: ${identity!.shortView}'));
    });
  }

  Future<void> saveQr() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('qr_raw', qrCtl.text.trim());
    if (!mounted) return;
    final id = QrIdentity.parse(qrCtl.text);
    setState(() {
      identity = id;
      qrMessage = qrCtl.text.trim().isEmpty
          ? ''
          : (id == null ? 'Metin tanınmadı' : (id.serialOnly ? 'Seri no kabul edildi: ${id.shortView}' : 'Sensör: ${id.shortView}'));
    });
  }

  String nameOf(ScanResult r) => r.device.platformName.isNotEmpty
      ? r.device.platformName
      : r.advertisementData.advName;

  bool hasFf30(ScanResult r) =>
      r.advertisementData.serviceUuids.any((g) => g == Guid('ff30'));

  bool hasSibMfg(ScanResult r) =>
      r.advertisementData.manufacturerData.containsKey(0x55AA);

  bool isMatch(ScanResult r) =>
      identity != null && identity!.matchesAdvertisedName(nameOf(r));

  Future<void> scan() async {
    if (!mounted) return;
    setState(() {
      scanning = true;
      status = 'Bluetooth durumu kontrol ediliyor...';
      results = [];
    });
    try {
      var st = FlutterBluePlus.adapterStateNow;
      if (st == BluetoothAdapterState.unknown) {
        st = await FlutterBluePlus.adapterState
            .where((x) => x != BluetoothAdapterState.unknown)
            .first
            .timeout(const Duration(seconds: 6));
      }
      if (!mounted) return;
      if (st == BluetoothAdapterState.unauthorized) {
        setState(() => status =
            'BLUETOOTH İZNİ YOK. Ayarlar → Gizlilik ve Güvenlik → Bluetooth → Juggluco4iOS\'u aç.');
        return;
      }
      if (st != BluetoothAdapterState.on) {
        setState(() => status = 'Bluetooth kapalı veya hazır değil (durum: $st). Denetim Merkezi\'nden aç.');
        return;
      }
      setState(() => status = 'Taranıyor (15 sn)... durum: $st');
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 15));
      await FlutterBluePlus.isScanning
          .where((x) => x == false)
          .first
          .timeout(const Duration(seconds: 25));
      if (mounted) {
        setState(() => status = 'Tarama bitti. ${results.length} cihaz bulundu.');
      }
    } catch (e) {
      if (mounted) setState(() => status = 'HATA: $e');
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  @override
  void dispose() {
    sub?.cancel();
    adapterSub?.cancel();
    qrCtl.dispose();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sorted = [...results]..sort((a, b) {
        int rank(ScanResult r) =>
            isMatch(r) ? 0 : ((hasFf30(r) || hasSibMfg(r)) ? 1 : 2);
        final ma = rank(a);
        final mb = rank(b);
        if (ma != mb) return ma.compareTo(mb);
        return b.rssi.compareTo(a.rssi);
      });
    return Scaffold(
      appBar: AppBar(title: const Text('Sensör ekle')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: qrCtl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'QR metni veya QR altındaki seri no',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => saveQr(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Kamerayla Oku'),
              onPressed: () async {
                final v = await Navigator.push<String>(
                    context, MaterialPageRoute(builder: (_) => const QrScanPage()));
                if (v != null && v.isNotEmpty) {
                  qrCtl.text = v;
                  await saveQr();
                }
              },
            ),
          ),
        ),
        if (qrMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(alignment: Alignment.centerLeft, child: Text(qrMessage)),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: ElevatedButton(
            onPressed: scanning ? null : scan,
            child: Text(scanning ? 'Taranıyor...' : 'Yeniden Tara'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(status.isEmpty ? '${results.length} cihaz bulundu' : '$status  (${results.length} cihaz)'),
        ),
        Expanded(
          child: ListView(
            children: sorted
                .map((r) => ListTile(
                      leading: Icon(
                          isMatch(r)
                              ? Icons.check_circle
                              : ((hasFf30(r) || hasSibMfg(r)) ? Icons.sensors : Icons.bluetooth),
                          color: isMatch(r) || hasFf30(r) || hasSibMfg(r) ? Colors.green : null),
                      title: Text(nameOf(r).isEmpty ? '(isimsiz)' : nameOf(r)),
                      subtitle: Text(
                          '${isMatch(r) ? "QR ile eşleşti  |  " : ""}${hasFf30(r) ? "FF30 servisi VAR  |  " : ""}${hasSibMfg(r) ? "Sibionics olabilir  |  " : ""}${r.device.remoteId}  |  RSSI ${r.rssi}'
                          '${r.advertisementData.serviceUuids.isEmpty ? "" : "\nservis: ${r.advertisementData.serviceUuids.join(", ")}"}'),
                      isThreeLine: r.advertisementData.serviceUuids.isNotEmpty,
                      onTap: () {
                        FlutterBluePlus.stopScan();
                        Navigator.pop(context, r);
                      },
                    ))
                .toList(),
          ),
        ),
      ]),
    );
  }
}
