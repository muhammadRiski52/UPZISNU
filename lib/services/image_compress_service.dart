import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// Service utilitas untuk mengompresi foto bukti penyaluran zakat secara otomatis.
/// 
/// Mengubah resolusi gambar menjadi maksimal 1024px (sisi terpanjang) 
/// dan mengompresi format JPEG ke quality 70%.
/// Hasilnya foto hanya berukuran ~50 KB - 120 KB (hemat hingga 95% storage Supabase),
/// namun kualitas visual tetap sangat jelas dan tajam untuk bukti dokumentasi.
class ImageCompressService {
  /// Kompresi gambar byte array
  static Future<Uint8List> compressImageBytes(Uint8List rawBytes) async {
    // Jalankan di isolate terpisah via compute() agar UI tidak lag/patah-patah saat kompresi
    return await compute(_processCompression, rawBytes);
  }

  static Uint8List _processCompression(Uint8List bytes) {
    try {
      final image = img.decodeImage(bytes);
      if (image == null) return bytes;

      // Orientasi foto otomatis (berdasarkan EXIF kamera)
      final oriented = img.bakeOrientation(image);

      // Skala ulang jika lebar atau tinggi melebihi 1024px
      img.Image resized;
      const int maxDimension = 1024;

      if (oriented.width > maxDimension || oriented.height > maxDimension) {
        if (oriented.width >= oriented.height) {
          resized = img.copyResize(oriented, width: maxDimension);
        } else {
          resized = img.copyResize(oriented, height: maxDimension);
        }
      } else {
        resized = oriented;
      }

      // Encode kembali ke JPEG kualitas 70 (sangat optimal untuk bukti foto lapangan)
      final compressedBytes = img.encodeJpg(resized, quality: 70);
      return Uint8List.fromList(compressedBytes);
    } catch (e) {
      debugPrint('Gagal kompresi foto, menggunakan file asli: $e');
      return bytes;
    }
  }
}
