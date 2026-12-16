# E-ZAKATNU (Flutter)

Aplikasi pengelolaan zakat (UPZISNU Kecamatan Pontianak Utara) dengan peran Warga, Amil, dan Super Admin.
Login Amil dan Super Admin memakai akun Supabase (nama + sandi). Warga masuk tanpa login.
Setup database: lihat `SETUP_DATABASE.md`.

## Membangun APK untuk HP Android
1. Pasang [Flutter SDK](https://docs.flutter.dev/get-started/install) (proyek ini dibuat dengan Flutter 3.27.4 atau lebih baru), Android Studio, dan JDK 17. Jalankan `flutter doctor` sampai semuanya hijau.
2. Buka terminal di folder proyek ini, lalu:
   ```powershell
   flutter pub get
   .\installer\build-apk.ps1
   ```
3. APK ada di `installer\output\` (salinan juga tetap tersedia di `build\app\outputs\flutter-apk\`). Untuk hampir semua HP modern pakai `app-arm64-v8a-release.apk`.
4. Kirim APK ke HP, buka, dan izinkan "Instal dari sumber tidak dikenal". Atau sambungkan HP (USB debugging aktif) dan jalankan `flutter install`.

## Membangun aplikasi Windows portable

Pastikan Visual Studio 2022 dengan workload **Desktop development with C++** terpasang, lalu jalankan dari root proyek:

```powershell
.\installer\build-windows.ps1
```

File Windows portable (EXE, DLL, dan data aplikasi) tersimpan di `installer\output\windows\`. APK Android tersimpan langsung di `installer\output\`; kedua hasil aman berdampingan. Panduan lengkap dan opsi installer Windows tersedia di [`installer/BUILD_INSTALLER.md`](installer/BUILD_INSTALLER.md).

Kunci Supabase (publishable) sudah tertanam sebagai nilai bawaan di `lib/services/supabase_service.dart`, jadi tidak perlu `--dart-define`. Untuk memakai proyek Supabase lain:
`flutter build apk --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
Jangan pernah memasang service_role / secret key di aplikasi.

## Menjalankan saat pengembangan
```bash
flutter run            # pilih perangkat yang tersambung
flutter run -d chrome  # versi web
```

## Versi web
`flutter build web` menghasilkan `build/web/`, yang bisa diunggah ke hosting. Kamera di web butuh HTTPS.

## Catatan
- Data disimpan di Supabase. Tanpa kunci Supabase, aplikasi menampilkan halaman petunjuk konfigurasi.
- APK rilis ditandatangani dengan kunci debug (cukup untuk pemakaian pribadi). Untuk Google Play, buat keystore sendiri.
- Ikon aplikasi sudah dibuat dari `assets/icon/app_icon.png`. Bila logo diganti, jalankan `dart run flutter_launcher_icons`.
- Kamera langsung tidak tersedia di Windows, macOS, dan Chrome desktop; gunakan Upload. Proyek ini hanya menyertakan platform Android dan Web.
- Notifikasi saat ini berupa pemberitahuan di dalam aplikasi. Notifikasi push saat aplikasi tertutup memerlukan Firebase Cloud Messaging.
- `web_preview/index.html` adalah preview web statis lama yang masih memakai sandi demo; buka langsung di browser.
