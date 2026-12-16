# Aplikasi Mobile Repository Skripsi FT UNIRA

Aplikasi Flutter untuk menelusuri katalog skripsi Peminatan Informatika,
Fakultas Teknik, Universitas Madura. Aplikasi ini memakai API backend yang sama
dengan versi web (`../../backend`).

## Fitur

- **Beranda** — pengantar repository, dua peminatan (Business Intelligence dan
  Smart Agriculture), serta alur kerja pengelolaan skripsi.
- **Katalog** — daftar skripsi yang sudah disetujui, lengkap dengan cover,
  pencarian judul/nama mahasiswa, filter peminatan, filter tahun, dan urutan
  terbaru/terlama.
- **Detail skripsi** — informasi mahasiswa, program studi, peminatan, tahun,
  status, abstrak, serta tombol **Buka PDF** dan **Unduh PDF** yang terpisah.
  PDF dibuka di penampil dalam aplikasi (pdfrx) dan dapat disimpan ke folder
  Downloads perangkat (file_saver).
- **Akun** — login untuk role mahasiswa, kaprodi, dan tendik. Mahasiswa dapat
  memilih **Akun Lokal** (email Repository) atau **SIMAT UNIRA** (NIM +
  password). Sesi (token + profil) disimpan di perangkat, jadi pengguna tetap
  masuk setelah aplikasi ditutup. Token dikirim sebagai header
  `Authorization: Bearer ...`.
- **Registrasi mahasiswa** — tautan **Daftar Sekarang** di halaman login membuka
  formulir nama, email, password, dan konfirmasi password. Akun baru selalu
  dibuat sebagai mahasiswa berstatus menunggu verifikasi Tendik; NIM dan
  program studi dilengkapi Tendik setelah disetujui.
- **Dashboard per peran** — mahasiswa: pemilihan peminatan, pemetaan, pengajuan
  skripsi (unggah PDF dan cover), serta status pengajuan; kaprodi: persetujuan
  pengajuan, ringkasan keputusan, pencarian, dan pemetaan; tendik: verifikasi
  registrasi, pengelolaan data mahasiswa, dan pemantauan dokumen repository.
- **Data mahasiswa & dokumen** (khusus tendik) — dua tab: direktori mahasiswa
  (cari/filter peminatan/angkatan, tambah, edit, hapus) dan dokumen repository
  (cari judul/nama/NIM, filter status dan angkatan, ringkasan kelengkapan berkas,
  detail, serta buka/unduh PDF). Keputusan setujui/tolak tetap milik Kaprodi.
- **Verifikasi skripsi** (khusus kaprodi) — tab menunggu dan riwayat dengan
  ringkasan statistik, pencarian, filter keputusan, dan pagination.
- **Skripsi Saya** (khusus mahasiswa) — status pengajuan: disetujui, diajukan,
  ditolak (beserta alasan penolakan dan nama verifikator), NIM, tanggal
  pengajuan, cover, serta tombol buka dan unduh PDF.

## Prasyarat

- Flutter 3.47 atau lebih baru (Dart SDK `^3.13.4`, sesuai `pubspec.yaml`).
- Backend repository skripsi sudah berjalan.
- Untuk Android: Android Studio + emulator, atau HP dengan USB debugging.
- Untuk web: Chrome/Edge.

## 1. Menjalankan backend

```bash
cd ../../backend
npm install
npm run dev
```

Aktifkan MySQL yang berisi database proyek terlebih dahulu (di Windows ini
bisa melalui Laragon). Pastikan backend dan koneksi ke database merespons:

```bash
curl http://127.0.0.1:3000/health
# {"status":"ok"}
curl http://127.0.0.1:3000/api/skripsi/public
```

Katalog publik hanya memuat skripsi berstatus `disetujui`. HTTP 200 dengan
`data: []` berarti katalog kosong; menjalankan seed bukan perbaikan koneksi.

## 2. Menjalankan aplikasi

Dari root repo (Windows) tersedia skrip pembantu:

```powershell
.\run-mobile.ps1                 # buka di Chrome, port 5000
.\run-mobile.ps1 -Target android # HP Android lewat kabel USB
.\run-mobile.ps1 -Target windows # desktop Windows (butuh Visual Studio C++)
```

Skrip otomatis berpindah ke `frontend/mobile`, mengecek backend, lalu menjalankan
`flutter run`. Bisa juga dijalankan dengan klik ganda `run-mobile.cmd`.

Atau manual:

```bash
cd frontend/mobile
flutter pub get
flutter run
```

> `flutter run` **harus** dijalankan dari `frontend/mobile`, bukan dari root repo.
> Jika muncul `No pubspec.yaml file found`, berarti terminal berada di folder
> yang salah.

### Alamat API per platform

`ApiService` memilih alamat server secara otomatis:

| Target | URL default |
| --- | --- |
| Web (Chrome/Edge) | `http://localhost:3000` |
| Android (default) | `http://127.0.0.1:3000`, dengan `adb reverse tcp:3000 tcp:3000` |
| Windows / Linux / macOS / iOS Simulator | `http://localhost:3000` |

Untuk Android Emulator tanpa reverse, gunakan alias komputer `10.0.2.2`:

```bash
flutter run -d <id-emulator> --dart-define=API_BASE_URL=http://10.0.2.2:3000
```

### Login SIMAT UNIRA (mobile)

Login SIMAT hanya tersedia untuk role **Mahasiswa**. Kaprodi dan Tendik tetap
memakai akun lokal Repository.

- Aplikasi memanggil `POST /api/auth/simat/login` pada backend Repository.
  Flutter tidak pernah mengakses API SIMAT secara langsung.
- Status yang ditampilkan: **menunggu verifikasi Tendik** (202), **profil belum
  terverifikasi** (424), atau **perlu peninjauan Tendik** (403).
- Password dan token SIMAT tidak disimpan. Hanya JWT Repository yang disimpan
  di `flutter_secure_storage`; profil non-rahasia disimpan di
  `SharedPreferences`.
- Halaman profil menampilkan NIM, program studi, angkatan, status akademik,
  metode login, dan badge **Terverifikasi SIMAT UNIRA**. Nama, NIM, dan program
  studi dari SIMAT tidak dapat diubah dari aplikasi. Peminatan, skripsi, dan
  pemetaan tetap bersumber dari database Repository.
- Untuk pengujian, jalankan backend dengan database uji
  (`.\run-web-test-backend.ps1`) dan pastikan `SIMAT_ENABLED=true` serta
  `SIMAT_MODE=http` pada `backend/.env.web-test`.

### HP fisik melalui USB (Windows)

Aktifkan **USB debugging** di Opsi pengembang HP, buka kunci layar, lalu
sambungkan kabel USB data. Saat muncul dialog sidik jari RSA, ketuk **Izinkan**
untuk laptop Anda. Dari root repo, jalankan `.\run-mobile.cmd -Target android`.
Launcher memeriksa `/health` dari PC, memilih satu perangkat USB, lalu memeriksa
hasil `adb reverse --list` sebelum menjalankan Flutter. Jika kabel
tercabut atau perangkat/ADB dimulai ulang, jalankan lagi launcher.

Untuk memeriksa setiap langkah secara manual, jalankan dari `frontend/mobile`:

```powershell
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"  # sesuaikan jika SDK di lokasi lain
& $adb devices -l                     # status HP harus "device"
$serial = & $adb -d get-serialno
& $adb -s $serial reverse tcp:3000 tcp:3000
& $adb -s $serial reverse --list      # harus ada tcp:3000 tcp:3000
flutter run -d $serial --dart-define=API_BASE_URL=http://127.0.0.1:3000
```

Uji `http://127.0.0.1:3000/health` lalu `/api/skripsi/public` di Chrome **HP**.
Di build debug, terminal Flutter mencatat `[API] GET .../api/skripsi/public`
atau `[API] POST .../api/auth/login`, diikuti status HTTP atau sebab transport.
HTTP 401/403 berarti request sampai ke backend; periksa akun, role dan pesan
yang ditampilkan. Setelah mengganti `--dart-define`, hentikan sesi Flutter HP
dan jalankan kembali (hot reload tidak mengganti nilai build).

**Jika debugger melaporkan `Error connecting to the service protocol` / OS 1225:**
Port dinamis di pesan ini adalah jalur alat debug laptop ke Dart VM di HP.
`adb reverse` untuk API adalah jalur berbeda, dari HP ke backend. Saat sesi debug
aktif, `& $adb forward --list` menunjukkan port yang diteruskan ke perangkat.
Jangan memasang reverse untuk nomor port debugger dari log lama.

1. Jika `unauthorized`, buka kunci HP dan setujui dialog RSA. Jika `offline`
   atau daftar kosong, cabut/pasang kabel, coba kabel data atau port USB lain,
   lalu periksa `devices -l` lagi. Di Windows, periksa **Android ADB Interface**
   di Device Manager bila HP tetap tidak muncul.
2. Setelah status `device`, pasang ulang reverse dan jalankan ulang Flutter.
   Jika API di Chrome HP bekerja tetapi debugger masih ditolak, jalankan
   `flutter run -v -d $serial` untuk melihat pembuatan forward/attach. Untuk
   membandingkan, gunakan `flutter run --no-dds -d $serial` sekali. Ini tidak
   memperbaiki USB offline. Untuk melihat log API saat debugger putus tetapi
   ADB sudah terhubung kembali: `& $adb -s $serial logcat -s flutter:I`.
3. Di laptop, `curl.exe --noproxy "*" http://127.0.0.1:3000/health` menguji
   backend tanpa proxy untuk request itu. Jika hanya koneksi melalui proxy yang
   gagal, periksa pengecualian `localhost` dan `127.0.0.1`. Jalur USB ini tidak
   memerlukan pembukaan port inbound ke LAN atau mematikan firewall.

### Web

Backend hanya mengizinkan origin `http://localhost:5000`,
`http://127.0.0.1:5000`, dan `http://localhost:3000` (lihat CORS di
`backend/src/app.ts`). Karena `flutter run -d chrome` memakai port acak, jalankan
dengan port yang diizinkan:

```bash
flutter run -d chrome --web-port 5000
```

### iOS / macOS

- iOS: `ios/Runner/Info.plist` sudah memuat `NSAllowsLocalNetworking` agar HTTP
  ke localhost/jaringan lokal tidak diblokir ATS saat pengembangan.
- macOS: `com.apple.security.network.client` sudah ditambahkan pada
  `DebugProfile.entitlements` dan `Release.entitlements` agar sandbox
  mengizinkan koneksi keluar.

Keduanya memerlukan macOS + Xcode.

## Akun demo

Tersedia setelah seed backend dijalankan pada database pengujian. Password
ditetapkan lewat konfigurasi lokal seed dan tidak dipublikasikan di dokumentasi.

| Peran | Email | Password |
| --- | --- | --- |
| Tendik | `tendik@unira.com` | ditetapkan oleh seed lokal |
| Kaprodi | `kaprodi@unira.com` | ditetapkan oleh seed lokal |
| Mahasiswa | lihat data `users` di database | sesuai data seed |

Password mahasiswa hasil seed dapat berbeda antar-database karena di-hash dengan
bcrypt. Jika login mahasiswa gagal, periksa akun di tabel `users` atau buat akun
baru lewat versi web. Login juga memeriksa kecocokan `role` yang dipilih dengan
role akun di server.

## Struktur proyek

```
lib/
├── main.dart                 # MaterialApp + navigasi bawah (Beranda/Katalog/Akun)
├── models/
│   └── skripsi.dart          # Model data + parsing JSON yang aman
├── services/
│   ├── api_service.dart      # HTTP client, alamat API, token, penanganan error
│   ├── auth_service.dart     # Sesi login persisten (SharedPreferences)
│   └── pdf_service.dart      # Muat PDF + simpan ke folder Downloads
├── utils/
│   └── pdf_helper.dart       # Aksi buka & unduh PDF
├── widgets/
│   └── pdf_action_buttons.dart # Tombol Buka PDF dan Unduh PDF
└── pages/
    ├── home_page.dart        # Beranda
    ├── katalog_page.dart     # Katalog + pencarian & filter
    ├── detail_page.dart      # Detail skripsi + aksi PDF
    ├── pdf_viewer_page.dart  # Penampil PDF dalam aplikasi (pdfrx)
    ├── login_page.dart       # Login & halaman akun
    ├── registrasi_mahasiswa_page.dart # Formulir registrasi akun mahasiswa
    ├── registrasi_page.dart  # Verifikasi pendaftaran oleh Tendik
    └── skripsi_saya_page.dart # Status pengajuan milik mahasiswa
test/
└── widget_test.dart          # Tes model, API, sesi, dan smoke test UI
```

## Pengujian

```bash
flutter analyze     # harus "No issues found!"
flutter test
flutter build apk --debug
flutter build web --release
```

## Troubleshooting

| Gejala | Penyebab & solusi |
| --- | --- |
| Katalog menampilkan "Tidak dapat terhubung ke server" | Backend belum jalan, alamat API salah, atau firewall memblokir port 3000. Cek `http://localhost:3000/health`. |
| `Connection refused` di Android Emulator | Pasang reverse untuk emulator itu atau gunakan override `10.0.2.2` di atas. |
| Katalog dan login gagal di HP fisik | Periksa `[API]`, status USB dan `reverse --list`. Jalankan kembali launcher jika pemetaan port hilang. |
| Web menampilkan error CORS | Jalankan `flutter run -d chrome --web-port 5000`. |
| Cover tidak muncul | Cek `http://localhost:3000/uploads/covers/...` di browser; pastikan file cover ada di backend. |
| PDF tidak terbuka atau gagal diunduh | Pastikan `fileUrl` tidak kosong dan endpoint `GET /api/skripsi/:id/file` (login) atau `GET /api/skripsi/:id/download` (publik) mengembalikan PDF. Untuk Android 9 ke bawah, izinkan akses penyimpanan saat diminta. |
| Request menggantung lalu gagal | Timeout klien 15 detik; periksa koneksi ke backend. |
| `flutter test` gagal di hook `pdfium_dart` (`No compiler configured`) | Jangan naikkan `pdfrx` ke 2.7+ tanpa toolchain C. Proyek ini dipin ke `pdfrx` 2.6.6 yang memakai PDFium siap pakai. |
| Login gagal "Email atau password salah" padahal benar | Pastikan role yang dipilih cocok dengan role akun (mahasiswa/kaprodi/tendik) dan akun berstatus aktif. |
| Kembali ke aplikasi tapi sudah logout | Token kedaluwarsa atau ditolak server (401). Aplikasi otomatis menghapus sesi; silakan login lagi. |
| "Fitur ini hanya tersedia untuk mahasiswa" di Skripsi Saya | Halaman tersebut hanya untuk role mahasiswa; kaprodi/tendik memakai versi web. |
| Build Android gagal `Could not start ... cmake.exe ... Access is denied` | Daemon Gradle basi/terkunci antivirus. Hentikan daemon lalu build ulang: `cd android; .\gradlew --stop` (set `JAVA_HOME` ke JDK Android Studio bila perlu), lalu `flutter build apk --debug`. |

## Batasan yang diketahui

- Aplikasi mobile sudah mencakup alur utama web: registrasi mahasiswa, katalog,
  detail skripsi, pengajuan skripsi, peminatan, pemetaan, verifikasi registrasi,
  pengelolaan data mahasiswa, pemantauan dokumen, dan persetujuan Kaprodi.
  Perubahan kata sandi belum tersedia karena API memang belum menyediakannya.
- `pdfrx` dipin ke versi `2.6.6` agar build memakai PDFium siap pakai tanpa
  toolchain C. Menaikkan ke `pdfrx` 2.7+ mewajibkan MSVC/MinGW/Clang karena
  build hook `pdfium_dart` mengompilasi PDFium gate.
- Token disimpan di `SharedPreferences` (belum terenkripsi). Untuk produksi,
  gunakan `flutter_secure_storage`.
- Pencarian dan filter masih dilakukan di sisi klien setelah seluruh data
  katalog diunduh.
- Build release Android masih memakai debug signing key (lihat
  `android/app/build.gradle.kts`) dan `usesCleartextTraffic` aktif untuk
  kebutuhan pengembangan lokal. Ganti ke HTTPS + signing key produksi sebelum
  dipublikasikan.
