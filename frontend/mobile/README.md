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
  status, abstrak, serta tombol **Buka PDF Skripsi**.
- **Akun** — login untuk role mahasiswa, kaprodi, dan tendik, lalu melihat
  profil dan keluar.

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

Pastikan backend merespons:

```bash
curl http://localhost:3000/health
# {"status":"ok"}
```

Jika database belum berisi data, jalankan seed terlebih dahulu (lihat
`backend/package.json`, mis. `npm run db:seed`).

## 2. Menjalankan aplikasi

```bash
cd frontend/mobile
flutter pub get
flutter run
```

### Alamat API per platform

`ApiService` memilih alamat server secara otomatis:

| Target | URL default |
| --- | --- |
| Web (Chrome/Edge) | `http://localhost:3000` |
| Android Emulator | `http://10.0.2.2:3000` |
| Windows / Linux / macOS / iOS Simulator | `http://localhost:3000` |

Alamat bisa dioverride tanpa mengubah kode:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000
```

### Android Emulator

Jalankan seperti biasa. `10.0.2.2` adalah alias localhost komputer dari dalam
emulator, jadi backend di PC bisa diakses.

### HP Android fisik

`10.0.2.2` **tidak berlaku** di HP fisik. Pilih salah satu:

```bash
# Opsi A — teruskan port lewat USB
adb reverse tcp:3000 tcp:3000
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:3000

# Opsi B — akses lewat Wi-Fi (PC dan HP di jaringan yang sama)
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000
```

Pastikan firewall Windows mengizinkan port `3000` untuk Opsi B.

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

Tersedia setelah seed backend dijalankan:

| Peran | Email | Password |
| --- | --- | --- |
| Tendik | `tendik@unira.com` | `tendik123` |
| Kaprodi | `kaprodi@unira.com` | `kaprodi123` |
| Mahasiswa | `mahasiswa@unira.ac.id` | `121212` |

## Struktur proyek

```
lib/
├── main.dart                 # MaterialApp + navigasi bawah (Beranda/Katalog/Akun)
├── models/
│   └── skripsi.dart          # Model data + parsing JSON yang aman
├── services/
│   └── api_service.dart      # HTTP client, alamat API, penanganan error
└── pages/
    ├── home_page.dart        # Beranda
    ├── katalog_page.dart     # Katalog + pencarian & filter
    ├── detail_page.dart      # Detail skripsi + buka PDF
    └── login_page.dart       # Login & halaman akun
test/
└── widget_test.dart          # Tes model, util API, dan smoke test UI
```

## Pengujian

```bash
flutter analyze     # harus "No issues found!"
flutter test        # 6 tes harus lulus
flutter build apk --debug
flutter build web --release
```

## Troubleshooting

| Gejala | Penyebab & solusi |
| --- | --- |
| Katalog menampilkan "Tidak dapat terhubung ke server" | Backend belum jalan, alamat API salah, atau firewall memblokir port 3000. Cek `http://localhost:3000/health`. |
| `Connection refused` di Android Emulator | URL harus `10.0.2.2`, bukan `127.0.0.1`. Jalankan ulang `flutter run`. |
| Katalog error di HP fisik | Gunakan `--dart-define=API_BASE_URL=...` atau `adb reverse` (lihat bagian HP fisik). |
| Web menampilkan error CORS | Jalankan `flutter run -d chrome --web-port 5000`. |
| Cover tidak muncul | Cek `http://localhost:3000/uploads/covers/...` di browser; pastikan file cover ada di backend. |
| Tombol PDF tidak membuka apa pun | Pastikan `fileUrl` tidak kosong dan route `GET /api/skripsi/:id/download` mengembalikan PDF. Perangkat butuh browser/aplikasi PDF. |
| Request menggantung lalu gagal | Timeout klien 15 detik; periksa koneksi ke backend. |

## Batasan yang diketahui

- Login belum menyimpan token secara persisten (sesi hilang saat aplikasi
  ditutup) dan belum ada halaman khusus per role.
- Belum ada registrasi akun, unggah skripsi, pemilihan peminatan, atau alur
  persetujuan Kaprodi di aplikasi mobile.
- Pencarian dan filter masih dilakukan di sisi klien setelah seluruh data
  katalog diunduh.
- Build release Android masih memakai debug signing key (lihat
  `android/app/build.gradle.kts`) dan `usesCleartextTraffic` aktif untuk
  kebutuhan pengembangan lokal. Ganti ke HTTPS + signing key produksi sebelum
  dipublikasikan.
