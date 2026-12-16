import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

const _frame = Color(0xFFB9F1D1);
const _ink = Color(0xFF0D1110);

/// Halaman pemindai QR. Mengembalikan kode transaksi (String) lewat Navigator.pop,
/// atau null bila dibatalkan.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final _ctrl = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _done = false;

  // mobile_scanner mendukung Android, iOS, macOS, dan Web (bukan Windows/Linux).
  bool get _didukung =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// Menerima kode polos, atau dengan awalan "EZAKATNU:".
  String _bersihkan(String raw) {
    var k = raw.trim();
    if (k.toUpperCase().startsWith('EZAKATNU:')) k = k.substring(9).trim();
    return k;
  }

  void _onDetect(BarcodeCapture cap) {
    if (_done) return;
    for (final b in cap.barcodes) {
      final v = b.rawValue;
      if (v != null && v.trim().isNotEmpty) {
        _done = true;
        Navigator.pop(context, _bersihkan(v));
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _ink,
        appBar: AppBar(
          title: const Text('Scan QR Nota',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          backgroundColor: _ink,
          foregroundColor: Colors.white,
          elevation: 0,
          bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1, color: Color(0xFF343D37))),
          actions: [
            if (_didukung) ...[
              IconButton(
                  tooltip: 'Senter',
                  icon: const Icon(Icons.flash_on),
                  onPressed: () => _ctrl.toggleTorch()),
              IconButton(
                  tooltip: 'Ganti kamera',
                  icon: const Icon(Icons.cameraswitch),
                  onPressed: () => _ctrl.switchCamera()),
            ]
          ],
        ),
        body: !_didukung
            ? const _Pesan(
                'Scan QR hanya tersedia di Android, iOS, dan browser.\n'
                'Di perangkat ini, ketik kode transaksi secara manual.')
            : Stack(children: [
                MobileScanner(
                  controller: _ctrl,
                  onDetect: _onDetect,
                  errorBuilder: (ctx, e, _) => _Pesan(e.errorCode ==
                          MobileScannerErrorCode.permissionDenied
                      ? 'Izin kamera ditolak. Aktifkan izin kamera untuk aplikasi ini di pengaturan perangkat.'
                      : 'Kamera tidak dapat dibuka.\nKetik kode transaksi secara manual.'),
                ),
                // Bingkai bidik
                Center(child: LayoutBuilder(builder: (context, constraints) {
                  final side = math.max(
                      0.0,
                      math.min(
                          240.0,
                          math.min(constraints.maxWidth - 48,
                              constraints.maxHeight - 112)));
                  return Container(
                    width: side,
                    height: side,
                    decoration: BoxDecoration(
                        border: Border.all(color: _frame, width: 3),
                        borderRadius: BorderRadius.circular(10)),
                  );
                })),
                const Positioned(
                    left: 16,
                    right: 16,
                    bottom: 32,
                    child: Text('Arahkan kamera ke QR code pada nota transaksi',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 15))),
              ]),
      );
}

class _Pesan extends StatelessWidget {
  final String t;
  const _Pesan(this.t);
  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(t,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 15))));
}
