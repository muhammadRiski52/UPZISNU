# Cara Build Release Android dan Windows

Kedua skrip berikut membangun target masing-masing dengan Flutter, lalu menyalin hasil distribusinya ke `installer\output\`. Flutter tetap memakai folder `build\` sebagai direktori kerja internal selama proses build; hasil akhir yang perlu dibagikan dikumpulkan di `installer\output\`.

## Prasyarat

- Flutter SDK dan dependensi proyek (`flutter pub get`)
- Untuk Windows: Visual Studio 2022 dengan workload **Desktop development with C++**
- Untuk membuat installer `.exe` Windows: Inno Setup 6 (opsional)

## Android APK

Jalankan dari root proyek:

```powershell
.\installer\build-apk.ps1
```

APK release per arsitektur disalin ke `installer\output\`, misalnya `app-arm64-v8a-release.apk` untuk kebanyakan ponsel modern. APK juga tetap tersedia dalam folder build Flutter.

## Aplikasi Windows portable

Jalankan dari root proyek:

```powershell
.\installer\build-windows.ps1
```

Skrip membangun Windows release, lalu mengganti isi `installer\output\windows\` dengan seluruh file runtime Windows (EXE, DLL, dan folder `data`). Jalankan `ezakatnu.exe` dari subfolder tersebut. File Android APK yang ada di root output tidak terhapus.

## Supaya APK dan Windows tersimpan bersama

Jalankan kedua skrip dari root proyek. Urutannya bebas:

```powershell
.\installer\build-apk.ps1
.\installer\build-windows.ps1
```

Hasil akhir:
- APK Android: `installer\output\*.apk`
- Aplikasi portable Windows (EXE, DLL, `data`): `installer\output\windows\`

Skrip Windows hanya memperbarui subfolder `windows`; skrip Android menyalin APK ke root output. Keduanya aman dijalankan dalam urutan apa pun, dan hasil satu platform tidak menghapus hasil platform lain.

## Installer Windows (.exe)

`build-windows.ps1` menghasilkan aplikasi portable, bukan installer wizard. Untuk membuat installer `.exe`, instal Inno Setup 6 lalu compile `installer\ezakatnu_setup.iss` melalui Inno Setup Compiler. File installer dibuat pada `installer\output\` sesuai `OutputDir` dalam skrip Inno Setup.

## Supabase

Kunci Supabase publishable boleh digunakan sebagai konfigurasi aplikasi. Jangan pernah memasukkan `service_role` atau secret key ke dalam aplikasi.
