import 'dart:async';
import 'dart:io';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Layanan Cetak Nota Serbaguna:
/// 1. Printer Mini Bluetooth Thermal (ESC/POS 58mm/80mm) - Sangat cocok untuk HP & printer VSC, Panda, iWare, dll.
/// 2. Printer Sistem Standar (Kabel USB, WiFi/Network, Driver Windows/Android print spooler).
class ThermalReceiptService {
  /// Format cetak nota thermal 58mm (PaperSize.mm58)
  static Future<List<int>> generateThermalReceipt({
    required String namaPosko,
    required String alamatLembaga,
    required List<List<String>> rows,
    required String kodeTransaksi,
    PaperSize paperSize = PaperSize.mm58,
  }) async {
    CapabilityProfile profile;
    try {
      profile = await CapabilityProfile.load();
    } catch (_) {
      try {
        await CapabilityProfile.ensureProfileLoaded(
            path: 'assets/resources/capabilities.json');
        profile = await CapabilityProfile.load();
      } catch (_) {
        // Fallback jika tidak ada file JSON: tetap load default
        profile = await CapabilityProfile.load(name: 'default');
      }
    }
    final generator = Generator(paperSize, profile);
    List<int> bytes = [];

    // Header Lembaga
    bytes += generator.reset();
    bytes += generator.text(
      'E-ZAKATNU',
      styles: const PosStyles(
        align: PosAlign.center,
        height: PosTextSize.size2,
        width: PosTextSize.size2,
        bold: true,
      ),
    );
    bytes += generator.text(
      'UPZIS KEC. PONTIANAK UTARA',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    );
    bytes += generator.text(
      namaPosko.toUpperCase(),
      styles: const PosStyles(align: PosAlign.center),
    );
    bytes += generator.text(
      '--------------------------------',
      styles: const PosStyles(align: PosAlign.center),
    );
    bytes += generator.text(
      'BUKTI PEMBAYARAN ZAKAT',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    );
    bytes += generator.text(
      '--------------------------------',
      styles: const PosStyles(align: PosAlign.center),
    );

    // Rincian Transaksi
    for (final item in rows) {
      if (item.length >= 2) {
        final label = item[0];
        final value = item[1];
        final bool isBold = label.contains('Zakat') || label.contains('Total');
        bytes += generator.row([
          PosColumn(
            text: label,
            width: 5,
            styles: const PosStyles(align: PosAlign.left),
          ),
          PosColumn(
            text: ': $value',
            width: 7,
            styles: PosStyles(align: PosAlign.right, bold: isBold),
          ),
        ]);
      }
    }

    bytes += generator.text(
      '--------------------------------',
      styles: const PosStyles(align: PosAlign.center),
    );

    // QR Code Kode Transaksi
    bytes += generator.text(
      'Validasi Transaksi:',
      styles: const PosStyles(align: PosAlign.center),
    );
    bytes += generator.qrcode(
      kodeTransaksi,
      size: QRSize.size4,
      cor: QRCorrection.M,
      align: PosAlign.center,
    );
    bytes += generator.text(
      kodeTransaksi,
      styles: const PosStyles(align: PosAlign.center, bold: true),
    );
    bytes += generator.feed(1);

    // Doa Penerima Zakat & Footer
    bytes += generator.text(
      'Ajarakallahu fiima a\'thaita,',
      styles:
          const PosStyles(align: PosAlign.center, fontType: PosFontType.fontB),
    );
    bytes += generator.text(
      'wa baaraka fiima abqaita,',
      styles:
          const PosStyles(align: PosAlign.center, fontType: PosFontType.fontB),
    );
    bytes += generator.text(
      'wa ja\'alahu laka thahuuraa.',
      styles:
          const PosStyles(align: PosAlign.center, fontType: PosFontType.fontB),
    );
    bytes += generator.feed(1);
    bytes += generator.text(
      'Simpan bukti ini sebagai tanda sah pembayaran.',
      styles:
          const PosStyles(align: PosAlign.center, fontType: PosFontType.fontB),
    );
    bytes += generator.feed(2);
    bytes += generator.cut();

    return bytes;
  }

  /// Cetak Thermal Receipt dalam format PDF roll 58mm untuk printer kabel USB / Print Spooler sistem
  static Future<void> printSystemThermalRoll({
    required String namaPosko,
    required List<List<String>> rows,
    required String kodeTransaksi,
  }) async {
    final doc = pw.Document();
    final font = await PdfGoogleFonts.nunitoRegular();
    final fontB = await PdfGoogleFonts.nunitoBold();

    // 58mm width thermal roll format (~204 pt width, continuous height)
    final rollFormat = PdfPageFormat(58 * PdfPageFormat.mm, double.infinity,
        marginAll: 3 * PdfPageFormat.mm);

    doc.addPage(
      pw.Page(
        pageFormat: rollFormat,
        build: (context) {
          return pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 4),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text('E-ZAKATNU',
                    style: pw.TextStyle(font: fontB, fontSize: 13)),
                pw.Text('UPZIS KEC. PONTIANAK UTARA',
                    style: pw.TextStyle(font: fontB, fontSize: 7)),
                pw.Text(namaPosko.toUpperCase(),
                    style: pw.TextStyle(font: font, fontSize: 7)),
                pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
                pw.Text('BUKTI PEMBAYARAN ZAKAT',
                    style: pw.TextStyle(font: fontB, fontSize: 8)),
                pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
                pw.SizedBox(height: 3),
                for (final r in rows)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 1),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Expanded(
                          flex: 4,
                          child: pw.Text(r[0],
                              style: pw.TextStyle(font: font, fontSize: 7)),
                        ),
                        pw.Text(': ',
                            style: pw.TextStyle(font: font, fontSize: 7)),
                        pw.Expanded(
                          flex: 6,
                          child: pw.Text(
                            r[1],
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(
                              font: r[0].contains('Zakat') ||
                                      r[0].contains('Total')
                                  ? fontB
                                  : font,
                              fontSize: 7,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                pw.Divider(thickness: 0.5, borderStyle: pw.BorderStyle.dashed),
                pw.SizedBox(height: 3),
                pw.BarcodeWidget(
                  data: kodeTransaksi,
                  barcode: pw.Barcode.qrCode(),
                  width: 65,
                  height: 65,
                ),
                pw.SizedBox(height: 2),
                pw.Text(kodeTransaksi,
                    style: pw.TextStyle(font: fontB, fontSize: 8)),
                pw.SizedBox(height: 5),
                pw.Text(
                  'Ajarakallahu fiima a\'thaita, wa baaraka fiima abqaita, wa ja\'alahu laka thahuuraa.',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                      font: font, fontSize: 6, fontStyle: pw.FontStyle.italic),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Simpan bukti ini sebagai tanda sah pembayaran.',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                      font: font, fontSize: 5.5, color: PdfColors.grey700),
                ),
                pw.SizedBox(height: 10),
              ],
            ),
          );
        },
      ),
    );

    await Printing.layoutPdf(
      name: 'Nota_$kodeTransaksi',
      onLayout: (format) async => doc.save(),
    );
  }
}

/// Dialog Pemilih Koneksi Printer Bluetooth
/// - Android/iOS: Gunakan print_bluetooth_thermal (Classic BT paired list)
/// - Windows: Gunakan COM port langsung (Bluetooth SPP/Serial Port Profile)
class BluetoothPrinterDialog extends StatefulWidget {
  final List<int> bytesToPrint;
  final VoidCallback onFallbackSystemPrint;

  const BluetoothPrinterDialog({
    super.key,
    required this.bytesToPrint,
    required this.onFallbackSystemPrint,
  });

  @override
  State<BluetoothPrinterDialog> createState() => _BluetoothPrinterDialogState();
}

class _BluetoothPrinterDialogState extends State<BluetoothPrinterDialog> {
  // Android/iOS state
  List<BluetoothInfo> _devices = [];
  // Windows state
  final List<String> _windowsComPorts = [];
  String? _selectedComPort;

  bool _isLoading = true;
  bool _isPrinting = false;
  String _status = '';
  String? _connectedMac;

  bool get _isWindows => !kIsWeb && Platform.isWindows;

  @override
  void initState() {
    super.initState();
    if (_isWindows) {
      _scanWindowsComPorts();
    } else {
      _scanPairedPrinters();
    }
  }

  // ── Windows: Scan COM ports yang tersedia ─────────────────────────────────
  Future<void> _scanWindowsComPorts() async {
    setState(() {
      _isLoading = true;
      _status = 'Mencari COM port Bluetooth...';
      _windowsComPorts.clear();
    });

    try {
      final found = <String>{};

      // 1. Dapatkan port names dari System.IO.Ports.SerialPort
      try {
        final psRes = await Process.run('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          '[System.IO.Ports.SerialPort]::getportnames()'
        ]).timeout(const Duration(seconds: 3));

        final regex = RegExp(r'COM\d+');
        for (final m in regex.allMatches(psRes.stdout.toString())) {
          found.add(m.group(0)!);
        }
      } catch (_) {}

      // 2. Dapatkan juga dari Registry SERIALCOMM (pelengkap)
      try {
        final regRes = await Process.run(
                'reg', ['query', r'HKLM\HARDWARE\DEVICEMAP\SERIALCOMM'])
            .timeout(const Duration(seconds: 2));

        final regex = RegExp(r'COM\d+');
        for (final m in regex.allMatches(regRes.stdout.toString())) {
          found.add(m.group(0)!);
        }
      } catch (_) {}

      final sorted = found.toList();
      sorted.sort((a, b) {
        final numA = int.tryParse(a.replaceAll('COM', '')) ?? 0;
        final numB = int.tryParse(b.replaceAll('COM', '')) ?? 0;
        return numA.compareTo(numB);
      });

      setState(() {
        _windowsComPorts.addAll(sorted);
        _isLoading = false;
        if (sorted.isEmpty) {
          _status = 'Tidak ada COM port Bluetooth ditemukan.\n'
              'Pastikan printer sudah di-pair di Pengaturan Bluetooth Windows,\n'
              'atau gunakan input manual COM port di bawah.';
        } else {
          _selectedComPort = sorted.contains(_selectedComPort)
              ? _selectedComPort
              : sorted.first;
          _status = 'Pilih COM port printer Bluetooth Anda\n'
              '(tersedia ${sorted.length} port: ${sorted.join(', ')}):';
        }
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _status =
            'Gagal mendeteksi COM port: $e\nSilakan masukkan COM port manual di bawah.';
      });
    }
  }

  // ── Android/iOS: Scan paired BT devices ──────────────────────────────────
  Future<void> _scanPairedPrinters() async {
    setState(() {
      _isLoading = true;
      _status = 'Memeriksa Bluetooth...';
    });

    try {
      final bool bluetoothEnabled =
          await PrintBluetoothThermal.bluetoothEnabled;
      if (!bluetoothEnabled) {
        setState(() {
          _isLoading = false;
          _status = 'Bluetooth mati. Silakan nyalakan Bluetooth HP Anda.';
        });
        return;
      }

      final List<BluetoothInfo> pairedDevices =
          await PrintBluetoothThermal.pairedBluetooths;
      setState(() {
        _devices = pairedDevices;
        _isLoading = false;
        _status = pairedDevices.isEmpty
            ? 'Tidak ada printer paired. Hubungkan (pair) printer VSC di Pengaturan Bluetooth HP terlebih dahulu.'
            : 'Pilih printer thermal bluetooth Anda:';
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _status = 'Error mendeteksi Bluetooth: $e';
      });
    }
  }

  // ── Windows: Cetak via System.IO.Ports.SerialPort ─────────────────────────
  Future<void> _printToComPort(String comPort) async {
    setState(() {
      _isPrinting = true;
      _status =
          'Mengirim nota ke $comPort...\n(Menghubungkan via Bluetooth Serial)';
    });

    try {
      // 1. Simpan bytes nota ke file sementara
      final tempDir = Directory.systemTemp;
      final tempFile = File('${tempDir.path}\\ezakatnu_receipt.bin');
      await tempFile.writeAsBytes(widget.bytesToPrint);

      // 2. Kirim ke serial port menggunakan System.IO.Ports.SerialPort
      final escapedPath = tempFile.path.replaceAll('\\', '\\\\');
      final psScript = '''
\$port = New-Object System.IO.Ports.SerialPort '$comPort', 9600, 'None', 8, 'One'
\$port.WriteTimeout = 5000
\$port.ReadTimeout = 2000
\$port.Open()
\$bytes = [System.IO.File]::ReadAllBytes('$escapedPath')
\$port.Write(\$bytes, 0, \$bytes.Length)
Start-Sleep -Milliseconds 400
\$port.Close()
Write-Output "SUCCESS"
''';

      final result = await Process.run(
        'powershell',
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-Command',
          psScript
        ],
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw TimeoutException(
            'Waktu koneksi habis. Printer $comPort tidak merespons.'),
      );

      // Hapus file sementara
      try {
        await tempFile.delete();
      } catch (_) {}

      if (result.exitCode == 0 &&
          result.stdout.toString().contains('SUCCESS')) {
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Nota berhasil dicetak ke $comPort!'),
              backgroundColor: const Color(0xFF066A45),
            ),
          );
        }
      } else {
        final errText = result.stderr.toString().trim().isNotEmpty
            ? result.stderr.toString().trim()
            : result.stdout.toString().trim();
        throw Exception(
            errText.isNotEmpty ? errText : 'Gagal mengirim data ke $comPort.');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isPrinting = false;
          _status = 'Gagal mencetak ke $comPort:\n$e\n\n'
              'Tips:\n'
              '• Pastikan printer Bluetooth menyala & dalam jarak dekat.\n'
              '• Jika tidak merespons, coba pilih port pasangannya (mis. COM6).\n'
              '• Atau gunakan opsi Printer Kabel / Driver Sistem di bawah.';
        });
      }
    }
  }

  // ── Android/iOS: Hubungkan & cetak ───────────────────────────────────────
  Future<void> _connectAndPrint(BluetoothInfo device) async {
    setState(() {
      _isLoading = true;
      _status = 'Menghubungkan ke ${device.name}...';
    });

    try {
      final bool connected = await PrintBluetoothThermal.connect(
          macPrinterAddress: device.macAdress);
      if (connected) {
        setState(() {
          _connectedMac = device.macAdress;
          _status = 'Mengirim data ke printer...';
        });

        final bool result =
            await PrintBluetoothThermal.writeBytes(widget.bytesToPrint);
        if (mounted) {
          if (result) {
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Nota berhasil dicetak ke ${device.name}!'),
                backgroundColor: const Color(0xFF066A45),
              ),
            );
          } else {
            setState(() {
              _isLoading = false;
              _status = 'Gagal mencetak data ke printer.';
            });
          }
        }
      } else {
        setState(() {
          _isLoading = false;
          _status =
              'Gagal tersambung ke ${device.name}. Pastikan printer menyala & dekat.';
        });
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _status = 'Gagal: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.bluetooth_audio, color: Color(0xFF2FA878)),
          SizedBox(width: 8),
          Expanded(
              child:
                  Text('Cetak Nota Bluetooth', style: TextStyle(fontSize: 16))),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Info tambahan untuk Windows
            if (_isWindows)
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF16251E),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: const Color(0xFF2FA878).withValues(alpha: 0.3)),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline,
                        color: Color(0xFF2FA878), size: 15),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Mode Windows: Printer Bluetooth harus sudah di-pair di '
                        'Pengaturan → Bluetooth & Perangkat Windows, '
                        'dan tersedia sebagai COM port (Serial Port).',
                        style:
                            TextStyle(fontSize: 10, color: Color(0xFF8ABBA0)),
                      ),
                    ),
                  ],
                ),
              ),

            Text(_status,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
            const SizedBox(height: 12),

            // Loading spinner
            if (_isLoading || _isPrinting)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: CircularProgressIndicator(color: Color(0xFF2FA878)),
                ),
              )
            // Windows: Pilih COM port
            else if (_isWindows) ...[
              if (_windowsComPorts.isNotEmpty) ...[
                const Text('COM Port:',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                // Dropdown pilih COM port
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    border: Border.all(
                        color: const Color(0xFF2FA878).withValues(alpha: 0.5)),
                    borderRadius: BorderRadius.circular(8),
                    color: const Color(0xFF16251E),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedComPort,
                      isExpanded: true,
                      dropdownColor: const Color(0xFF16251E),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      items: _windowsComPorts.map((port) {
                        return DropdownMenuItem(
                          value: port,
                          child: Row(
                            children: [
                              const Icon(Icons.settings_input_component,
                                  size: 16, color: Color(0xFF2FA878)),
                              const SizedBox(width: 8),
                              Text(port),
                              const SizedBox(width: 6),
                              const Text('(Bluetooth Serial)',
                                  style: TextStyle(
                                      fontSize: 10, color: Colors.grey)),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) =>
                          setState(() => _selectedComPort = val),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                // Tombol Cetak
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2FA878),
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  icon: const Icon(Icons.print, color: Colors.white, size: 18),
                  label: const Text('Cetak ke Printer Bluetooth',
                      style: TextStyle(color: Colors.white)),
                  onPressed: _selectedComPort != null
                      ? () => _printToComPort(_selectedComPort!)
                      : null,
                ),
                const SizedBox(height: 6),
                // Manual COM port input
                _ManualComPortInput(
                  onSubmit: (port) => _printToComPort(port),
                ),
              ],
            ]
            // Android/iOS: Daftar perangkat paired
            else if (_devices.isNotEmpty)
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _devices.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final d = _devices[i];
                    final isConnected = d.macAdress == _connectedMac;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFF16251E),
                        child: Icon(Icons.print,
                            color: Color(0xFF2FA878), size: 18),
                      ),
                      title: Text(d.name.isNotEmpty ? d.name : 'Unknown Device',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 13)),
                      subtitle: Text(d.macAdress,
                          style: const TextStyle(fontSize: 11)),
                      trailing: isConnected
                          ? const Icon(Icons.check_circle,
                              color: Color(0xFF2FA878))
                          : const Icon(Icons.chevron_right, size: 18),
                      onTap: () => _connectAndPrint(d),
                    );
                  },
                ),
              ),

            const SizedBox(height: 12),
            // Fallback: Printer kabel/sistem
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(40),
                side: const BorderSide(color: Color(0xFF2FA878)),
              ),
              onPressed: () {
                Navigator.pop(context);
                widget.onFallbackSystemPrint();
              },
              icon: const Icon(Icons.print, size: 16, color: Color(0xFF2FA878)),
              label: const Text('Gunakan Printer Kabel / Driver Sistem',
                  style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isWindows ? _scanWindowsComPorts : _scanPairedPrinters,
          child: const Text('Refresh'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    );
  }
}

/// Widget input manual COM port (jika COM port tidak terdeteksi otomatis)
class _ManualComPortInput extends StatefulWidget {
  final void Function(String port) onSubmit;
  const _ManualComPortInput({required this.onSubmit});

  @override
  State<_ManualComPortInput> createState() => _ManualComPortInputState();
}

class _ManualComPortInputState extends State<_ManualComPortInput> {
  bool _showInput = false;
  final _ctrl = TextEditingController(text: 'COM5');

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_showInput) {
      return TextButton(
        onPressed: () => setState(() => _showInput = true),
        child: const Text('Input COM port manual',
            style: TextStyle(fontSize: 11, color: Colors.grey)),
      );
    }
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _ctrl,
            decoration: InputDecoration(
              labelText: 'COM port (mis. COM5)',
              labelStyle: const TextStyle(fontSize: 12),
              isDense: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            style: const TextStyle(fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2FA878)),
          onPressed: () {
            final port = _ctrl.text.trim().toUpperCase();
            if (port.startsWith('COM')) widget.onSubmit(port);
          },
          child: const Text('Cetak', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}
