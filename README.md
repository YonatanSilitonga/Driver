# MUSTGO Driver

Aplikasi mobile kapten MUSTGO.

## Konfigurasi API

Build tanpa konfigurasi akan memakai production:

```text
https://api.controltowerslb.tech/api/v1
```

Konfigurasi environment disimpan di `config/`:

| File | Kegunaan |
| --- | --- |
| `config/prod.json` | Build production, wajib HTTPS |
| `config/dev-usb.json` | Development lewat kabel USB + `adb reverse` |
| `config/dev-local.example.json` | Contoh development lewat Wi-Fi/LAN |
| `config/dev-local.json` | Lokal per developer, tidak di-commit |

Untuk development lewat Wi-Fi, salin contoh lalu ganti IP dengan IP laptop:

```powershell
Copy-Item config/dev-local.example.json config/dev-local.json
```

`config/dev-local.json` sudah masuk `.gitignore`. Jangan menaruh IP LAN,
password, atau token di file yang di-commit.

## Menjalankan

USB + `adb reverse`:

```powershell
C:\Users\User\AppData\Local\Android\Sdk\platform-tools\adb.exe reverse tcp:8080 tcp:8080
flutter run --dart-define-from-file=config/dev-usb.json
```

Wi-Fi/LAN:

```powershell
flutter run --dart-define-from-file=config/dev-local.json
```

Production:

```powershell
flutter build apk --release --dart-define-from-file=config/prod.json
```

## VS Code

Launch configuration tersedia di `.vscode/launch.json`:

- **Mobile - Local USB**: menjalankan `adb reverse` lalu debug via USB.
- **Mobile - Local WiFi**: memakai `config/dev-local.json`.
- **Mobile - Production**: build release dengan `config/prod.json`.

Jika `adb` tidak berada di `%LOCALAPPDATA%\Android\Sdk\platform-tools`,
sesuaikan path pada `.vscode/tasks.json`.

Catatan:

- `--dart-define` manual akan menimpa nilai dari file konfigurasi. Pilih salah
  satu, jangan mencampur keduanya.
- Fallback URL hanya aktif di non-production dan hanya untuk request
  `GET`/`HEAD`/`OPTIONS`; request `POST` tidak pernah dialihkan otomatis.
- Pemeriksaan update aplikasi hanya berjalan pada build production.
- Build production menolak `API_URL` non-HTTPS atau host lokal/privat.
