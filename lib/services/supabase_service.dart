import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'image_compress_service.dart';

/// Kunci sudah tertanam sebagai nilai bawaan, jadi cukup jalankan: flutter run -d chrome
/// Kunci "publishable" memang aman dipasang di aplikasi.
/// JANGAN PERNAH memasang service_role / secret key di aplikasi.
const _url = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://lvznnhqvfjzvkplyblum.supabase.co',
);
const _anon = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: 'sb_publishable_Qof-53Ve3Fkl0t0Cr3CXEA_7LBc5gL0',
);

class Db {
  Db._();
  static SupabaseClient get c => Supabase.instance.client;

  static bool ok = false;
  static Future<void> init() async {
    if (_url.isEmpty || _anon.isEmpty) return;
    await Supabase.initialize(url: _url, publishableKey: _anon);
    ok = true;
  }

  // ---------- Auth ----------
  // Username amil/admin dipetakan ke email internal. Contoh: amil_posko01 -> amil_posko01@ezakatnu.id
  static String _email(String username) =>
      '${username.trim().toLowerCase()}@ezakatnu.id';

  /// Amil login dengan NAMA yang didaftarkan super admin. Email internalnya dicari
  /// lewat fungsi database email_login; bila tidak ketemu, pakai pola lama (mis. admin).
  static Future<String> _emailFor(String username) async {
    try {
      final r = await c.rpc('email_login', params: {'p_username': username});
      if (r is String && r.isNotEmpty) return r;
    } catch (_) {/* jatuh ke pola lama */}
    return _email(username);
  }

  /// Mengembalikan profil (role, posko_id) atau melempar exception bila gagal / akun nonaktif.
  static Future<Map<String, dynamic>> login(
      String username, String password) async {
    await c.auth.signInWithPassword(
        email: await _emailFor(username), password: password);
    final p = await c
        .from('profiles')
        .select('nama, role, posko_id, aktif')
        .eq('id', c.auth.currentUser!.id)
        .single();
    if (p['aktif'] != true) {
      await c.auth.signOut();
      throw Exception('Akun nonaktif');
    }
    return p;
  }

  static Future<void> logout() => c.auth.signOut();

  /// Pesan error yang ringkas dan terbaca (bukan dump exception).
  static String err(Object e) {
    if (e is PostgrestException) return e.message;
    if (e is StorageException) return e.message;
    if (e is AuthException) return e.message;
    return '$e';
  }

  // ---------- Warga (publik / anon) ----------
  static Future<List<Map<String, dynamic>>> ringkasanPosko() async =>
      List<Map<String, dynamic>>.from(
          await c.from('v_ringkasan_posko').select().order('nomor'));

  static Future<List<Map<String, dynamic>>> mustahiqPublik(int poskoId) async =>
      List<Map<String, dynamic>>.from(await c
          .from('v_mustahiq_publik')
          .select()
          .eq('posko_id', poskoId)
          .order('nama'));

  static Future<Map<String, dynamic>?> cariTransaksi(String kode) async {
    final r = await c.rpc('cari_transaksi', params: {'p_kode': kode.trim()});
    return (r as List).isEmpty ? null : Map<String, dynamic>.from(r.first);
  }

  static String? fotoUrl(String? path) => path == null
      ? null
      : c.storage.from('bukti-penyaluran').getPublicUrl(path);

  /// Notifikasi realtime untuk Warga (hanya baris baru setelah berlangganan).
  static Stream<List<Map<String, dynamic>>> notifikasi() => c
      .from('notifikasi')
      .stream(primaryKey: ['id'])
      .order('created_at', ascending: false)
      .limit(20);

  // ---------- Tabel harga zakat (baca: semua orang, ubah: super admin) ----------
  static Future<List<Map<String, dynamic>>> hargaZakat() async =>
      List<Map<String, dynamic>>.from(await c
          .from('harga_zakat')
          .select()
          .order('tahun', ascending: false)
          .order('kelas'));

  /// Simpan harga kelas 1..N untuk satu tahun (urutan list = kelas 1, 2, ...).
  static Future<void> simpanHarga(int tahun, List<num> harga) async {
    await c.from('harga_zakat').upsert([
      for (var i = 0; i < harga.length; i++)
        {'tahun': tahun, 'kelas': i + 1, 'harga': harga[i]}
    ], onConflict: 'tahun,kelas');
  }

  /// Buat tahun baru dengan harga 0 ("belum ditetapkan") untuk kelas 1-6.
  static Future<void> tambahTahunHarga(int tahun) async {
    await c.from('harga_zakat').upsert([
      for (var k = 1; k <= 6; k++) {'tahun': tahun, 'kelas': k, 'harga': 0}
    ], onConflict: 'tahun,kelas', ignoreDuplicates: true);
  }

  // ---------- Amil / Super Admin ----------
  static Future<List<Map<String, dynamic>>> muzakki({int? poskoId}) async {
    var q = c.from('muzakki').select();
    if (poskoId != null) q = q.eq('posko_id', poskoId);
    return List<Map<String, dynamic>>.from(
        await q.order('created_at', ascending: false));
  }

  /// kode_transaksi dibuat otomatis oleh database; baris hasil insert dikembalikan untuk nota.
  static Future<Map<String, dynamic>> tambahMuzakki({
    required int poskoId,
    required String nama,
    required String jenis, // fitrah | mal | penghasilan
    num uang = 0,
    num beras = 0,
    num infaq = 0,
    num sedekah = 0,
  }) =>
      c
          .from('muzakki')
          .insert({
            'posko_id': poskoId,
            'nama': nama,
            'jenis': jenis,
            'zakat_uang': uang,
            'zakat_beras': beras,
            'infaq': infaq,
            'sedekah': sedekah,
            'dicatat_oleh': c.auth.currentUser!.id,
          })
          .select()
          .single();

  static Future<void> tambahMustahiq(
          int poskoId, String nama, String alamat, String golongan) =>
      c.from('mustahiq').insert({
        'posko_id': poskoId,
        'nama': nama,
        'alamat': alamat,
        'golongan': golongan
      });

  /// Buat akun amil (Auth + profil) lewat fungsi database. Mengembalikan username.
  static Future<String> buatAkun(String nama, int poskoId, String sandi) async =>
      '${await c.rpc('admin_buat_akun', params: {
            'p_nama': nama,
            'p_posko': poskoId,
            'p_sandi': sandi
          })}';

  /// Edit nama, posko, dan (opsional) sandi akun amil.
  static Future<void> editAkun(
          String id, String nama, int poskoId, String? sandi) =>
      c.rpc('admin_edit_akun', params: {
        'p_id': id,
        'p_nama': nama,
        'p_posko': poskoId,
        'p_sandi': sandi
      });

  /// Hapus data mustahiq beserta foto buktinya di Storage.
  static Future<void> hapusMustahiq(String id) async {
    final r = await c.from('mustahiq').select('foto_path').eq('id', id);
    final path = r.isEmpty ? null : r.first['foto_path'] as String?;
    final deleted = await c
        .from('mustahiq')
        .delete()
        .eq('id', id)
        .select('id');
    if (deleted.isEmpty) {
      throw Exception(
          'Data mustahiq tidak ditemukan atau akun tidak memiliki izin menghapusnya');
    }
    if (path != null) await _hapusFoto([path]);
  }

  static Future<void> _hapusFoto(List<String> paths) async {
    try {
      for (var i = 0; i < paths.length; i += 100) {
        await c.storage
            .from('bukti-penyaluran')
            .remove(paths.sublist(i, i + 100 > paths.length ? paths.length : i + 100));
      }
    } catch (_) {/* foto yatim tidak boleh menggagalkan penghapusan data */}
  }

  /// Hapus akun amil secara utuh (Auth + profil) lewat fungsi database super admin.
  static Future<void> hapusAkun(String id) =>
      c.rpc('admin_hapus_akun', params: {'p_id': id});

  /// Hapus posko secara utuh: foto bukti, akun amil, muzakki, mustahiq, notifikasi.
  static Future<void> hapusPosko(int id) async {
    final r = await c
        .from('mustahiq')
        .select('foto_path')
        .eq('posko_id', id)
        .not('foto_path', 'is', null);
    final paths = [for (final x in r) '${x['foto_path']}'];
    await c.rpc('admin_hapus_posko', params: {'p_id': id});
    if (paths.isNotEmpty) await _hapusFoto(paths);
  }

  /// Data grafik kumulatif dari tabel muzakki. poskoId null = seluruh posko.
  /// mode: 'jam' | 'hari' | 'bulan'.
  static Future<List<Map<String, dynamic>>> grafik(
          int? poskoId, String mode) async =>
      List<Map<String, dynamic>>.from(await c
          .rpc('grafik_zis', params: {'p_posko': poskoId, 'p_mode': mode}));

  /// Unggah foto (dari galeri atau kamera) lalu tandai mustahiq sudah disalurkan.
  /// Nama file unik per unggahan, jadi tidak perlu upsert (yang menuntut policy SELECT).
  static Future<void> konfirmasiPenyaluran({
    required String mustahiqId,
    required int poskoId,
    required Uint8List foto,
    num nominalUang = 0,
    num nominalBeras = 0,
  }) async {
    // Kompresi otomatis sebelum diunggah ke storage Supabase
    final Uint8List compressedFoto =
        await ImageCompressService.compressImageBytes(foto);

    final path =
        '$poskoId/${mustahiqId}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await c.storage.from('bukti-penyaluran').uploadBinary(path, compressedFoto,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    try {
      final r = await c
          .from('mustahiq')
          .update({
            'status_penyaluran': true,
            'tanggal_penyaluran':
                DateTime.now().toIso8601String().substring(0, 10),
            'foto_path': path,
            'nominal_uang': nominalUang,
            'nominal_beras': nominalBeras,
            'disalurkan_oleh': c.auth.currentUser!.id,
          })
          .eq('id', mustahiqId)
          .select('id');
      if (r.isEmpty) {
        throw Exception(
            'Data mustahiq tidak ditemukan atau tidak ada izin mengubahnya');
      }
    } catch (_) {
      await _hapusFoto([path]); // jangan tinggalkan foto yatim
      rethrow;
    }
  }
}
