// ignore_for_file: depend_on_referenced_packages
import 'dart:io';
import 'package:excel/excel.dart' as xl;
import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// ─────────────────────────────────────────────
//  Warna tema UPZISNU
// ─────────────────────────────────────────────
const _hijauTua = PdfColor.fromInt(0xFF066A45);
const _hijauMuda = PdfColor.fromInt(0xFFD3EDDF);
const _hijauGaris = PdfColor.fromInt(0xFF2FA878);
const _abuAbu = PdfColor.fromInt(0xFFF5F5F5);
const _hitam = PdfColor.fromInt(0xFF1A1A1A);
const _putih = PdfColor.fromInt(0xFFFFFFFF);

// ─────────────────────────────────────────────
//  PDF — satu tabel per seksi, berwarna & rapi
// ─────────────────────────────────────────────
Future<void> eksporPdf(
  String judul,
  Map<String, List<List<String>>> secs, {
  String? qr,
  String lembaga = 'UPZISNU Kecamatan Pontianak Utara',
  String alamat = 'Kecamatan Pontianak Utara, Kota Pontianak',
}) async {
  await Printing.layoutPdf(
    name: judul,
    onLayout: (format) async {
      final doc = pw.Document();
      final font = await PdfGoogleFonts.nunitoRegular();
      final fontB = await PdfGoogleFonts.nunitoBold();

      doc.addPage(
        pw.MultiPage(
          pageFormat: format,
          margin: const pw.EdgeInsets.all(32),
          header: (_) => _buildHeader(judul, lembaga, alamat, fontB, font),
          footer: (ctx) => _buildFooter(ctx, font),
          build: (_) => [
            pw.SizedBox(height: 10),
            for (final e in secs.entries) ...[
              _sectionTitle(e.key, fontB),
              pw.SizedBox(height: 4),
              _buildTable(e.value, fontB, font),
              pw.SizedBox(height: 14),
            ],
            if (qr != null) _buildQr(qr, fontB, font),
          ],
        ),
      );
      return doc.save();
    },
  );
}

// Kop dokumen
pw.Widget _buildHeader(
    String judul, String lembaga, String alamat, pw.Font fontB, pw.Font font) {
  return pw.Container(
    decoration: const pw.BoxDecoration(
      color: _hijauTua,
      borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
    ),
    padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 14),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('E-ZAKATNU',
                style: pw.TextStyle(font: fontB, fontSize: 18, color: _putih)),
            pw.Text('Sistem Informasi Pengelolaan Zakat',
                style:
                    pw.TextStyle(font: font, fontSize: 9, color: _hijauMuda)),
            pw.SizedBox(height: 4),
            pw.Text(lembaga,
                style: pw.TextStyle(font: fontB, fontSize: 10, color: _putih)),
            pw.Text(alamat,
                style:
                    pw.TextStyle(font: font, fontSize: 8, color: _hijauMuda)),
          ],
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text('LAPORAN ZAKAT',
                style: pw.TextStyle(font: fontB, fontSize: 11, color: _putih)),
            pw.Text(
                judul
                    .replaceFirst('Laporan ', '')
                    .replaceFirst('Laporan', '')
                    .trim(),
                style: pw.TextStyle(font: font, fontSize: 8, color: _hijauMuda),
                textAlign: pw.TextAlign.right),
          ],
        ),
      ],
    ),
  );
}

// Footer halaman
pw.Widget _buildFooter(pw.Context ctx, pw.Font font) {
  return pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: [
      pw.Text('Dicetak oleh: E-ZAKATNU',
          style:
              pw.TextStyle(font: font, fontSize: 8, color: PdfColors.grey600)),
      pw.Text('Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}',
          style:
              pw.TextStyle(font: font, fontSize: 8, color: PdfColors.grey600)),
    ],
  );
}

// Judul seksi
pw.Widget _sectionTitle(String title, pw.Font fontB) {
  return pw.Container(
    decoration: const pw.BoxDecoration(
      border: pw.Border(left: pw.BorderSide(color: _hijauGaris, width: 3)),
    ),
    padding: const pw.EdgeInsets.only(left: 8, top: 2, bottom: 2),
    child: pw.Text(title,
        style: pw.TextStyle(font: fontB, fontSize: 11, color: _hitam)),
  );
}

// Tabel berwarna — header hijau tua, baris selang-seling, baris Total bold
pw.Widget _buildTable(List<List<String>> rows, pw.Font fontB, pw.Font font) {
  if (rows.isEmpty) return pw.SizedBox();

  final header = rows.first;
  final body = rows.skip(1).toList();
  final colCount = header.length;

  // Lebar kolom: kolom pertama lebih lebar
  final colWidths = {
    0: const pw.FlexColumnWidth(2.2),
    for (var c = 1; c < colCount; c++) c: const pw.FlexColumnWidth(1.5),
  };

  return pw.Table(
    columnWidths: colWidths,
    border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
    children: [
      // Header row
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _hijauTua),
        children:
            header.map((cell) => _cell(cell, fontB, 9, _putih, true)).toList(),
      ),
      // Data rows
      for (var r = 0; r < body.length; r++)
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: body[r].isNotEmpty && body[r][0] == 'Total'
                ? _hijauMuda
                : r.isOdd
                    ? _abuAbu
                    : _putih,
          ),
          children: body[r]
              .map((cell) => _cell(
                    cell,
                    body[r].isNotEmpty && body[r][0] == 'Total' ? fontB : font,
                    8.5,
                    _hitam,
                    body[r].isNotEmpty && body[r][0] == 'Total',
                  ))
              .toList(),
        ),
    ],
  );
}

pw.Widget _cell(
    String text, pw.Font font, double size, PdfColor color, bool bold) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
    child: pw.Text(text,
        style: pw.TextStyle(font: font, fontSize: size, color: color)),
  );
}

// Blok QR di bagian bawah nota
pw.Widget _buildQr(String qr, pw.Font fontB, pw.Font font) {
  return pw.Container(
    decoration: const pw.BoxDecoration(
      color: _hijauMuda,
      borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
    ),
    padding: const pw.EdgeInsets.all(12),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: qr,
            width: 90,
            height: 90,
            color: _hitam),
        pw.SizedBox(width: 14),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Scan QR untuk memeriksa data Anda',
                  style:
                      pw.TextStyle(font: fontB, fontSize: 10, color: _hitam)),
              pw.SizedBox(height: 4),
              pw.Text(
                  'Buka aplikasi E-ZAKATNU → pilih "Scan QR" di Dashboard, '
                  'lalu arahkan kamera ke kode ini. '
                  'Atau cari manual dengan kode transaksi:',
                  style:
                      pw.TextStyle(font: font, fontSize: 8.5, color: _hitam)),
              pw.SizedBox(height: 6),
              pw.Text(qr,
                  style: pw.TextStyle(
                      font: fontB, fontSize: 11, color: _hijauTua)),
            ],
          ),
        ),
      ],
    ),
  );
}

// ─────────────────────────────────────────────
//  EXCEL — file .xlsx dengan warna & border
// ─────────────────────────────────────────────
Future<void> eksporExcel(
  String judul,
  Map<String, List<List<String>>> secs,
) async {
  final wb = xl.Excel.createExcel();
  wb.delete('Sheet1'); // hapus sheet kosong bawaan

  // Warna Excel (ARGB hex)
  const hijauTuaHex = 'FF066A45';
  const abuHex = 'FFF5F5F5';
  const totalHex = 'FFC6E8D6';

  for (final entry in secs.entries) {
    final sheetName = _safeSheetName(entry.key);
    final sheet = wb[sheetName];
    final rows = entry.value;
    if (rows.isEmpty) continue;

    final colCount = rows.first.length;

    for (var r = 0; r < rows.length; r++) {
      for (var c = 0; c < rows[r].length; c++) {
        final cellRef =
            xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r);
        final cell = sheet.cell(cellRef);
        cell.value = xl.TextCellValue(rows[r][c]);

        final isHeader = r == 0;
        final isTotal =
            !isHeader && rows[r].isNotEmpty && rows[r][0] == 'Total';
        final isOddRow = !isHeader && !isTotal && r.isOdd;

        // Background
        final bgColor = isHeader
            ? hijauTuaHex
            : isTotal
                ? totalHex
                : isOddRow
                    ? abuHex
                    : 'FFFFFFFF';

        // Font
        final fontColor = isHeader ? 'FFFFFFFF' : 'FF1A1A1A';
        final bold = isHeader || isTotal;

        final border = xl.Border(
          borderStyle: xl.BorderStyle.Thin,
          borderColorHex: xl.ExcelColor.fromHexString('FFB0C4B1'),
        );
        cell.cellStyle = xl.CellStyle(
          bold: bold,
          fontColorHex: xl.ExcelColor.fromHexString(fontColor),
          backgroundColorHex: xl.ExcelColor.fromHexString(bgColor),
          horizontalAlign:
              c == 0 ? xl.HorizontalAlign.Left : xl.HorizontalAlign.Right,
          verticalAlign: xl.VerticalAlign.Center,
          leftBorder: border,
          rightBorder: border,
          topBorder: border,
          bottomBorder: border,
        );
      }
    }

    // Auto-width kolom (estimasi)
    for (var c = 0; c < colCount; c++) {
      int maxLen = 0;
      for (final row in rows) {
        if (c < row.length && row[c].length > maxLen) maxLen = row[c].length;
      }
      sheet.setColumnWidth(c, (maxLen * 1.3).clamp(10, 50).toDouble());
    }

    // Freeze baris header
    sheet.setRowHeight(0, 22);
  }

  // Tambah sheet "INFO" di depan
  _addInfoSheet(wb, judul);

  final bytes = wb.encode();
  if (bytes == null) return;

  final safeName = judul
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
      .replaceAll('  ', ' ')
      .trim();

  if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
    // Mobile / Web: gunakan file_saver dialog
    await FileSaver.instance.saveFile(
      name: safeName,
      bytes: Uint8List.fromList(bytes),
      ext: 'xlsx',
      mimeType: MimeType.microsoftExcel,
    );
  } else {
    // Desktop (Windows/Linux/macOS): simpan ke folder Dokumen
    final dir = await getApplicationDocumentsDirectory();
    final ts = DateTime.now();
    final fname =
        '${safeName}_${ts.year}${pad2(ts.month)}${pad2(ts.day)}_${pad2(ts.hour)}${pad2(ts.minute)}.xlsx';
    final file = File('${dir.path}/$fname');
    await file.writeAsBytes(bytes);
    _showSaveDialog(file.path);
  }
}

void _addInfoSheet(xl.Excel wb, String judul) {
  final s = wb['INFO'];
  final rows = [
    ['E-ZAKATNU — Sistem Informasi Pengelolaan Zakat'],
    ['UPZISNU Kecamatan Pontianak Utara'],
    [],
    ['Judul Laporan', judul],
    ['Dicetak pada', _nowStr()],
    [],
    ['Keterangan:'],
    ['• Baris hijau tua = kepala tabel'],
    ['• Baris hijau muda = baris Total'],
    ['• Baris abu-abu = baris selang-seling'],
  ];
  for (var r = 0; r < rows.length; r++) {
    for (var c = 0; c < rows[r].length; c++) {
      final cell =
          s.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r));
      cell.value = xl.TextCellValue(rows[r][c]);
      if (r == 0) {
        cell.cellStyle = xl.CellStyle(
          bold: true,
          fontColorHex: xl.ExcelColor.fromHexString('FF066A45'),
        );
      }
    }
  }
  s.setColumnWidth(0, 30);
  s.setColumnWidth(1, 40);
}

String _safeSheetName(String s) {
  // Excel sheet name: max 31 chars, no special chars
  final clean = s.replaceAll(RegExp(r'[\\/:*?\[\]]'), '').trim();
  return clean.length > 31 ? clean.substring(0, 31) : clean;
}

String _nowStr() {
  final d = DateTime.now();
  return '${pad2(d.day)}/${pad2(d.month)}/${d.year} ${pad2(d.hour)}:${pad2(d.minute)}';
}

String pad2(int n) => n.toString().padLeft(2, '0');

// Tampilkan snackbar/dialog path file yang disimpan
void Function(String)? _onFileSaved;
void setOnFileSaved(void Function(String) cb) => _onFileSaved = cb;
void _showSaveDialog(String path) => _onFileSaved?.call(path);
