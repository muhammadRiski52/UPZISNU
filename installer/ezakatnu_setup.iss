; ============================================================
; Inno Setup Script — E-ZAKATNU v1.0.1
; Sistem Informasi Pengelolaan Zakat — UPZISNU
; ============================================================

#define AppName      "E-ZAKATNU"
#define AppVersion   "1.0.1"
#define AppPublisher "UPZISNU Pontianak Utara"
#define AppExeName   "ezakatnu.exe"
#define AppURL       "https://upzisnu.id"
#define BuildDir     "..\build\windows\x64\runner\Release"

[Setup]
AppId={{B7A2C3D4-E5F6-7890-ABCD-EF1234567890}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}
AppUpdatesURL={#AppURL}
DefaultDirName={userpf}\{#AppName}
DefaultGroupName={#AppName}
AllowNoIcons=yes
; Simpan installer di folder output
OutputDir=output
OutputBaseFilename=EZakatnu_Setup_v{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
; Minimal Windows 10
MinVersion=10.0.17763
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
UninstallDisplayIcon={app}\{#AppExeName}
UninstallDisplayName={#AppName}
; Izinkan user pilih bahasa saat install
ShowLanguageDialog=auto

; Arsitektur 64-bit agar terinstall di Program Files (bukan Program Files x86)
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Buat ikon di Desktop"; GroupDescription: "Pintasan:"; Flags: unchecked

[Files]
; Executable utama
Source: "{#BuildDir}\{#AppExeName}";                 DestDir: "{app}"; Flags: ignoreversion

; Flutter engine & SEMUA plugin DLL
Source: "{#BuildDir}\*.dll";                         DestDir: "{app}"; Flags: ignoreversion

; Data Flutter (font, assets, engine data — wajib ada)
Source: "{#BuildDir}\data\*";                        DestDir: "{app}\data"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
; Menu Start
Name: "{group}\{#AppName}";           Filename: "{app}\{#AppExeName}"
Name: "{group}\Uninstall {#AppName}"; Filename: "{uninstallexe}"
; Desktop (opsional)
Name: "{autodesktop}\{#AppName}";     Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "Jalankan {#AppName} sekarang"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: filesandordirs; Name: "{app}"

[Code]
// Cek apakah Visual C++ Redistributable sudah terpasang
function VCRedistInstalled: Boolean;
var
  SubKey: String;
begin
  SubKey := 'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\X64';
  Result := RegKeyExists(HKLM, SubKey);
end;

procedure InitializeWizard;
begin
  if not VCRedistInstalled then
    MsgBox(
      'Perhatian: Visual C++ Redistributable 2015-2022 mungkin belum terinstal.' + #13#10 +
      'Jika aplikasi gagal dibuka, silakan instal dari:' + #13#10 +
      'https://aka.ms/vs/17/release/vc_redist.x64.exe',
      mbInformation, MB_OK
    );
end;
