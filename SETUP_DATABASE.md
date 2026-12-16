# Setup Database E-ZAKATNU (Supabase / PostgreSQL)

## 1. Siapkan proyek Flutter
Folder platform (`android/`, `web/`) sudah lengkap, jadi **tidak perlu** menjalankan `flutter create`. Cukup jalankan `flutter pub get` di folder proyek. Cara membangun APK ada di `README.md`.

## 2. Buat proyek Supabase
1. Buat proyek di https://supabase.com/dashboard.
2. Buka **SQL Editor**, tempel isi `supabase/migrations/001_init.sql`, lalu **Run**.
3. Buka **Authentication > Providers > Email**, matikan "Confirm email" (akun amil dibuat oleh admin, bukan mendaftar sendiri).
4. Buat pengguna admin di **Authentication > Users** (email `admin@ezakatnu.id`, sandi kuat, centang Auto Confirm), lalu jalankan insert `profiles` dan `poskos` yang ada di bagian bawah file SQL.

## 2b. Jalankan perbaikan
Setelah `001_init.sql`, jalankan juga `supabase/migrations/002_perbaikan.sql` di SQL Editor. File ini menambah policy Storage (konfirmasi penyaluran), fungsi hapus akun amil dan hapus posko utuh, serta fungsi `grafik_zis` untuk grafik dashboard.

## 2c. Jalankan fitur baru
Jalankan juga `supabase/migrations/003_fitur_baru.sql`. File ini menambah golongan mustahiq (8 asnaf), hak amil default 12,5%, grafik per periode, serta pembuatan dan edit akun amil dari dalam aplikasi.

## 3. Hubungkan aplikasi
Ambil **Project URL** dan **anon public key** di **Project Settings > API**, lalu:

```bash
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
```

`main.dart` sudah memanggil `Db.init()`. Untuk VS Code, isi kunci di `.vscode/launch.json` lalu tekan F5.

## 4. Pemetaan fitur prototipe ke database
| Fitur prototipe | Database |
|---|---|
| Login Amil (nomor posko + sandi) | Supabase Auth, username lalu email internal; peran di `profiles` |
| Dashboard Warga, ringkasan per posko | view `v_ringkasan_posko` |
| Rincian mustahiq + foto bukti | view `v_mustahiq_publik` + bucket `bukti-penyaluran` |
| Cari kode transaksi | fungsi `cari_transaksi(kode)` |
| Input muzakki + nota | tabel `muzakki`, kode dibuat otomatis oleh trigger |
| Notifikasi Warga | tabel `notifikasi` (Realtime), diisi trigger |
| Akses per posko untuk Amil | Row Level Security (`current_posko()`) |

## 5. Yang masih perlu dikerjakan
- **Akun Amil oleh Super Admin:** membuat pengguna Auth tidak bisa dilakukan dari aplikasi dengan anon key. Perlu Supabase Edge Function yang memakai service role dan hanya bisa dipanggil super admin.
- **Nominal penyaluran:** kolom `nominal_uang` / `nominal_beras` pada mustahiq belum ada di form konfirmasi prototipe. Tanpa itu, angka "tersalurkan" di dashboard bernilai 0.
- **Persentase hak amil:** isi `poskos.persen_hak_amil` sesuai kebijakan lembaga.
- **Notifikasi push** saat aplikasi tertutup memerlukan Firebase Cloud Messaging. Realtime hanya bekerja saat aplikasi terbuka.

## 6. Catatan keamanan dan privasi
- Jangan masukkan `service_role` key ke aplikasi atau repositori.
- Nama, alamat, dan foto penerima zakat bisa dilihat publik (sesuai prototipe). Pertimbangkan menyamarkan alamat dan foto.
- Format kode transaksi (`NN/DD/HH.MI/MM/YY`) mudah ditebak, sehingga orang lain bisa mencoba menebaknya lewat pencarian. Pertimbangkan menambah suffix acak dan pembatasan laju.
- Sandi demo prototipe (`amil123`, `admin123`) tidak dipakai di database.

## 7. Login di aplikasi
Login memakai **username + sandi**. Username `amil_posko01` dipetakan ke email `amil_posko01@ezakatnu.id`, jadi saat membuat pengguna di Authentication gunakan email tersebut (untuk admin: `admin@ezakatnu.id`, username `admin`). Peran dan posko diambil dari tabel `profiles`.

## 8. Belum terhubung
- **Buat akun amil, hapus akun, dan ganti sandi** dari aplikasi: perlu Edge Function dengan service role. Sementara itu, buat akun di dashboard Supabase (Authentication, lalu tambahkan baris di `profiles`). Edit nama/posko dan aktif/nonaktif sudah berfungsi dari aplikasi.
- Batas bawaan Supabase 1000 baris per permintaan; untuk data yang lebih besar perlu paginasi.

## 9. Scan QR pada nota (fitur baru)
Nota transaksi (layar dan PDF) kini memuat QR code berisi **kode transaksi**. Warga membuka Dashboard, menekan **Scan QR** di sebelah kolom pencarian, lalu data transaksi langsung tampil. Tidak ada perubahan database.

Izin kamera dan internet untuk Android **sudah terpasang** di `android/app/src/main/AndroidManifest.xml`, dan `minSdk` sudah 23. Tidak ada yang perlu ditambahkan.

- **iOS** (`ios/Runner/Info.plist`):
  `<key>NSCameraUsageDescription</key><string>Kamera dipakai untuk memindai QR pada nota zakat.</string>`
- **Web**: butuh HTTPS (atau localhost) agar kamera bisa diakses. Bila scan di Chrome tidak jalan, lihat petunjuk web pada dokumentasi paket `mobile_scanner`.
- **Windows/Linux**: pemindaian tidak didukung; pengguna tetap bisa mengetik kode manual.

## 10. Login amil memakai nama (migrasi 005)
Jalankan `supabase/migrations/005_login_nama.sql` di SQL Editor. Setelah itu amil login dengan **nama yang didaftarkan super admin** dan sandi dari super admin. Nama harus unik (huruf besar/kecil dianggap sama); bila ada yang kembar, tambahkan pembeda seperti nama belakang. Mengubah nama lewat menu Edit juga mengubah username login. Super admin tetap login dengan `admin`.

## 11. Tabel Zakat (harga zakat per kelas, migrasi 006)
Jalankan `supabase/migrations/006_harga_zakat.sql` di SQL Editor. Tabel `harga_zakat` berisi harga kelas 1-6 per tahun Masehi. Warga dan Amil hanya bisa melihat; **hanya Super Admin** yang bisa mengubah (menu **Tabel Zakat** → *Edit harga*) atau menambah tahun baru. Baris awal tahun 2027 diisi 0 dan tampil "Belum ditetapkan" sampai Super Admin mengisi sesuai keputusan Kementerian Agama.
