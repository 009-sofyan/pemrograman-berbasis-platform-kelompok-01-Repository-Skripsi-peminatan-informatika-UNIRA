# Integrasi Login SIMAT

Status: **Stage 1 (backend + web) selesai dan teruji. Mode HTTP asli kini
diaktifkan hanya pada lingkungan pengujian terpisah (`backend/.env.web-test`)
untuk menguji kredensial SIMAT asli. Endpoint profil masih 403 sehingga sesi
Repository belum dapat diterbitkan.** Aktivasi pada database utama tetap
menunggu izin tertulis dan penyelesaian akses profil dari pengelola SIMAT
UNIRA.

## 1. Cakupan yang sudah diimplementasikan

### Backend

- `GET /api/auth/simat/config` — menandai kesiapan login tanpa membocorkan
  alamat API, kode prodi, atau konfigurasi sensitif.
- `POST /api/auth/simat/login` — menerima NIM + password SIMAT. Password hanya
  berada di memori selama satu alur login dan tidak pernah disimpan/dicatat.
- Rate limit login SIMAT per kombinasi IP + NIM; hanya percobaan gagal yang
  dihitung.
- Klien `http` mengikuti kontrak JSON:API resmi:
  - `POST /v1/<token-path>` dengan `Content-Type: application/x-www-form-urlencoded`,
    `Accept: application/vnd.api+json`, body `username`, `password`, `client`,
    lalu mengambil `data.attributes.access`.
  - `GET /v1/<profile-path>` (dapat diubah lewat `SIMAT_PROFILE_PATH`) dengan
    `Authorization: Bearer <access>` dan `Accept: application/vnd.api+json`.
  - NIM diambil dari `data.id`; `nama`, `email`, `prodi`, `status`, `type`, dan
    `thumbnail` dari `data.attributes` (angka dinormalisasi ke string).
  - HTTPS wajib, timeout, batas ukuran respons, redirect ditolak, `no-store`.
  - Tidak ada fallback otomatis ke mock saat API gagal.
- Validasi profil SIMAT: NIM, tipe akun, program studi, dan status akademik.
  Semua daftar izin bersifat **fail-closed**; konfigurasi belum lengkap berarti
  login nonaktif, bukan menerima semua nilai.
- Profil tidak valid, gagal diurai, atau NIM tidak cocok menghasilkan HTTP 502
  dengan pesan tepat:
  `Identitas pengguna tidak dapat diverifikasi melalui UNIRA.`
- Respons 403 dari SIMAT menghentikan autentikasi dan dilaporkan sebagai
  penolakan akses; tidak ada upaya melewati pembatasan.
- Pencocokan akun Repository memakai data `mahasiswa.nim` sebagai bukti
  kepemilikan, dengan kredensial SIMAT yang mengautentikasi NIM tersebut.
  Email saja atau klaim NIM saja **tidak** dipakai untuk auto-linking; konflik
  (email SIMAT milik akun lain, klaim bentrok) masuk peninjauan Tendik.
- Akun baru dari SIMAT dibuat `PENDING_VERIFICATION` tanpa sesi akses dan tanpa
  baris `mahasiswa`. Baris `mahasiswa` tetap dibuat oleh alur persetujuan Tendik
  yang sudah ada; role/status tidak diubah otomatis.
- JWT Repository memuat `authProvider` dan klaim identitas SIMAT yang hanya
  dipakai untuk tampilan. Otorisasi tetap memakai role/status dari database dan
  status akun dibaca ulang pada setiap request.
- Profil menggabungkan identitas SIMAT (nama, NIM, prodi, status akademik) dengan
  data Repository (peminatan, skripsi, foto manual). Foto manual diutamakan.
- Login lokal Mahasiswa, Kaprodi, dan Tendik tetap berfungsi. Token lama tanpa
  `authProvider` diperlakukan sebagai sesi lokal.
- Log hanya memakai prefix `[simat:token]`, `[simat:profile]`, `[simat:photo]`
  dan hanya berisi tahapan/status HTTP/kategori error. Password, token, NIM,
  email, dan isi profil tidak pernah dicatat.

### Proxy foto SIMAT (opsional)

- Endpoint `GET /api/auth/simat/photo` memakai tiket bertanda tangan berumur
  satu jam dari respons login/`GET /api/auth/me`; tiket terikat pada ID pengguna
  dan hanya berlaku selama akun berstatus `ACTIVE`.
- Hanya path relatif dari klaim SIMAT yang diproses; URL dari klien tidak pernah
  dipakai. Host tujuan selalu `SIMAT_PHOTO_BASE_URL` (fallback
  `SIMAT_BASE_URL`), wajib HTTPS (kecuali HTTP lokal eksplisit di luar
  production). Redirect tidak diikuti (proteksi SSRF).
- Content-Type wajib `image/jpeg`, `image/png`, `image/gif`, atau `image/webp`
  dan harus cocok dengan magic bytes. Ukuran maksimal 512 KB.
- Cache internal maksimal satu jam; kegagalan dibalas 404 tanpa detail.
- Foto manual pengguna tetap dapat diunggah/dihapus dan selalu diutamakan.

### Frontend web

- Halaman login memiliki jalur SIMAT dengan status menunggu/penolakan yang jelas.
- Dashboard, navbar, sidebar, halaman profil, dan halaman akun menampilkan nama,
  NIM, email, prodi, angkatan (dari NIM tervalidasi), status akademik,
  foto/inisial, peminatan, role, metode login, dan label identitas SIMAT.
- Label **Terverifikasi SIMAT UNIRA** hanya tampil bila backend menyatakan
  `simatVerified` true untuk sesi aktif dan mode koneksi `http`. Mode mock
  ditandai **Mode Simulasi**.
- Overlay profil lokal tidak menimpa identitas SIMAT saat
  `identityLocked`/`simatVerified` true.

## 2. Konfigurasi

Semua variabel ada di `backend/.env` (contoh lengkap di `backend/.env.example`).

| Variabel | Wajib | Keterangan |
| --- | --- | --- |
| `SIMAT_ENABLED` | Ya | `false` sampai izin diperoleh. |
| `SIMAT_MODE` | Ya | Default `http`; `mock` hanya untuk automated testing/pengujian lokal. |
| `SIMAT_BASE_URL` | Mode `http` | Harus HTTPS; target resmi `https://simat.example.test`. |
| `SIMAT_CLIENT` | Mode `http` | Nilai `client` pada permintaan token; isi dari konfigurasi lokal (`<client-id>`). |
| `SIMAT_PROFILE_PATH` | Tidak | Default `/v1/<profile-path>`; sesuaikan dengan kontrak resmi. |
| `SIMAT_PRODI_INFORMATIKA` | Ya | Kode/nama prodi Informatika resmi (pisahkan koma). Isi dari konfigurasi lokal; jangan disimpan di repo publik. |
| `SIMAT_ALLOWED_STATUS` | Ya | Nilai status akademik yang diizinkan. Isi dari konfigurasi lokal. Daftar kosong menolak semua login. |
| `SIMAT_EXPECTED_TYPE` | Ya | Nilai tipe akun mahasiswa pada kontrak resmi. Isi dari konfigurasi lokal. Kosong berarti login nonaktif. |
| `SIMAT_PRODI_NAMA` | Tidak | Label prodi yang disimpan pada klaim akun baru (default `Informatika`). |
| `SIMAT_TIMEOUT_MS` | Tidak | Default 8000 ms. |
| `SIMAT_PHOTO_ENABLED` | Tidak | Nonaktif secara default; hanya jika akses foto disetujui. |
| `SIMAT_PHOTO_BASE_URL` | Tidak | Opsional; fallback ke `SIMAT_BASE_URL`. |
| `SIMAT_ALLOW_INSECURE_HTTP` | Tidak | Hanya untuk mock server lokal; selalu diabaikan di production. |
| `SIMAT_RATE_LIMIT_*` | Tidak | Default aman; kosongkan untuk memakai default. |

Catatan keamanan:

- Mode `mock` ditolak saat `NODE_ENV=production`.
- `SIMAT_MODE` yang tidak dikenal ditolak saat startup.
- Startup gagal jika `SIMAT_MODE=http` tanpa `SIMAT_BASE_URL` yang valid/HTTPS.
- Password SIMAT tidak boleh ditaruh di environment maupun file konfigurasi.
- Koneksi API SIMAT nyata saat ini hanya diaktifkan pada `backend/.env.web-test`
  untuk pengujian; database utama tetap memakai `SIMAT_ENABLED=false`.

## 3. Informasi yang masih harus dikonfirmasi ke pengelola SIMAT

1. Kode atau nama resmi Program Studi Informatika pada field `prodi`.
   Nilai aktual diisi pada konfigurasi lokal (tidak dipublikasikan di repo);
   minta bukti tertulis bila kontrak berubah.
2. Daftar nilai resmi status akademik dan nilai mana yang boleh login. Nilai
   aktual diisi pada konfigurasi lokal.
3. Nilai `data.attributes.type` untuk akun mahasiswa. Nilai aktual diisi pada
   konfigurasi lokal.
4. Scope/audience token, `client` yang berhak mengakses `/v1/<profile-path>`, dan
   persyaratan otorisasi profil. Ini adalah penghambat 403 saat ini.
5. Base URL, masa berlaku token, serta apakah ada sandbox.
6. Izin tertulis integrasi, batas laju permintaan, dan kemungkinan IP allowlist
   untuk endpoint profil.
7. Apakah endpoint profil memerlukan header/API key tambahan atau role akun
   tertentu.
8. Ketersediaan email pada profil; email hanya untuk deteksi konflik, bukan
   untuk auto-linking.
9. Apakah ada mekanisme refresh/revoke resmi dan alur SSO yang sebaiknya
   dipakai.
10. Izin pemakaian foto profil beserta header/otorisasi yang dibutuhkan untuk
    mengambil foto, serta aturan penanganan respons 403.

## 4. Usulan migrasi `user_auth_providers` (BELUM dijalankan)

Saat ini tautan SIMAT hanya hidup pada klaim JWT sesi. Tabel berikut diusulkan
agar keterkaitan provider bersifat persisten dan dapat diaudit, tanpa mengubah
role/status pengguna:

```sql
CREATE TABLE user_auth_providers (
  id INT AUTO_INCREMENT PRIMARY KEY,
  user_id INT NOT NULL,
  provider VARCHAR(32) NOT NULL,
  provider_user_id VARCHAR(64) NOT NULL,
  linked_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_verified_at TIMESTAMP NULL,
  verified_by INT NULL,
  UNIQUE KEY uq_user_auth_provider_user (user_id, provider),
  UNIQUE KEY uq_user_auth_provider_subject (provider, provider_user_id),
  CONSTRAINT fk_user_auth_provider_user
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_user_auth_provider_verifier
    FOREIGN KEY (verified_by) REFERENCES users(id) ON DELETE SET NULL
);
```

Aturan pengisian yang diusulkan:

- `provider = 'simat'`, `provider_user_id = NIM` tervalidasi.
- Baris hanya dibuat setelah login SIMAT sukses atau setelah Tendik menyetujui
  penautan; tidak ada backfill otomatis dari email/NIM lama.
- `verified_by` diisi Tendik untuk penautan manual; `NULL` untuk login SIMAT
  yang sudah terverifikasi.
- Tidak ada perubahan pada `users.role`/`users.status`.
- Migrasi dijalankan lewat `drizzle-kit generate` + `migrate` hanya setelah
  persetujuan. Database utama belum disentuh.

## 5. Batasan saat ini

- Mobile Flutter sudah terintegrasi untuk role **Mahasiswa** (Stage 2):
  login NIM + password lewat backend Repository, profil SIMAT, dan badge
  verifikasi. Kaprodi/Tendik tetap memakai akun lokal.
- Identitas SIMAT terverifikasi belum persisten di database; bila tabel
  `user_auth_providers` disetujui, status dapat dipertahankan antar sesi.
- `POST /v1/<token-path>` sudah diuji dengan kredensial asli pada lingkungan
  pengujian. `GET /v1/<profile-path>` masih 403 sehingga login berhenti dengan pesan
  "Autentikasi SIMAT berhasil, tetapi profil mahasiswa belum dapat
  diverifikasi." dan tidak menerbitkan sesi Repository.

## 6. Pengujian

```bash
cd backend
npm run build
npm run test:simat
npm test

cd ../frontend/web
npm run typecheck
npm run build
```

Hasil terakhir: `npm run test:simat` 62/62 lulus; `npm test` 106 tes dengan
103 lulus, 0 gagal, 3 dilewati karena fixture database uji tidak tersedia
(bukan kegagalan). `npm run build` backend dan `npm run typecheck`/`build`
frontend web lulus.

## 7. Urutan aktivasi setelah izin diperoleh

1. Isi variabel lingkungan yang telah dikonfirmasi (jangan menaruh password
   SIMAT di file atau kode).
2. Pastikan `SIMAT_ENABLED=false` sampai uji coba disetujui.
3. Jalankan build dan pengujian pada database uji terpisah.
4. Uji satu akun dengan izin pengelola, pantau log (tanpa kredensial/token).
5. Aktifkan `SIMAT_ENABLED=true` hanya untuk lingkungan yang disetujui.
6. Stage 2 mobile sudah tersedia untuk mahasiswa; uji dengan backend dan
   database pengujian (lihat `frontend/mobile/README.md`).

## 8. Status akses endpoint profil (12 Desember 2026)

Hasil uji manual pengguna:

- `POST https://simat.example.test/v1/<token-path>` berhasil dan mengembalikan access token
  serta refresh token.
- `GET https://simat.example.test/v1/<profile-path>` dengan `Authorization: Bearer <access>`
  tetap menghasilkan **403 Forbidden**, termasuk setelah memakai access token
  baru.

Pemeriksaan tambahan tanpa mengirim kredensial asli:

- `GET /v1/<profile-path>` tanpa header Authorization → `401 Unauthorized` dengan body
  JSON:API `{"errors":[{"status":"401","title":"Authorization Failed",
  "detail":"Autentifikasi gagal"}]}`.
- `GET /v1/<profile-path>` dengan Bearer dummy → `401 Unauthorized` (body identik).
- `OPTIONS /v1/<profile-path>` → `200 OK`. Header
  `Access-Control-Allow-Headers: Origin, X-Requested-With, Content-Type, Accept,
  Authorization` **tidak menyebut header/API key khusus**, jadi `Authorization`
  adalah satu-satunya kredensial yang diiklankan endpoint profil.
- `GET /v1/<profile-path>/` (dengan garis miring di akhir) → `404 Not Found`. Path
  `SIMAT_PROFILE_PATH=/v1/<profile-path>` sudah benar; jangan menambahkan `/`.
- `GET /v1/<token-path>` (GET, bukan POST) → `404 Not Found`.
- `GET /` dan `GET /v1` → `200` dengan
  `{"jsonapi":{"version":"1.0"},"meta":{"authors":"unira",...}}`, menandakan
  API memakai format JSON:API.
- `GET /v1/<profile-path>` dengan `Accept: application/vnd.api+json` maupun
  `Accept: application/json` → sama-sama `401` tanpa autentikasi. Header
  `Accept` tidak memengaruhi status.
- `POST /v1/<token-path>` dengan bentuk persis seperti klien (form-urlencoded,
  `Accept: application/vnd.api+json`, `client=<client-id>`) dan NIM dummy → `422`
  `{"errors":[{"status":"422","title":"Invalid Parameter","detail":"Tidak ada
  akun yang sesuai"}]}`.

Kesimpulan dari probe di atas: metode, path, `Content-Type`, `Accept`,
parameter `client`, dan header `Authorization` sudah sesuai. Tidak ada header
tambahan yang diiklankan. Karena itu `403` tidak dapat dijelaskan oleh kesalahan
format request.

Interpretasi:

- Format request token, `Content-Type`, `Accept`, dan pengambilan
  `data.attributes.access` sudah sesuai dengan kontrak referensi.
- Token dummy ditolak sebagai `401`, sedangkan token asli yang valid diterima
  secara autentikasi lalu ditolak `403` pada profil. Ini menunjukkan token
  dikenali, tetapi **otorisasi untuk endpoint profil belum diberikan**.
- `403` bukan bukti bahwa endpoint profil terbuka untuk umum dan bukan alasan
  untuk melakukan bypass, peniruan browser, atau manipulasi header.
- Kemungkinan penyebab berada di sisi server/kebijakan akses: scope/audience
  token, `client` yang berhak, role/izin akun, IP allowlist, header/API key
  tambahan, WAF, atau kontrak endpoint profil yang berbeda. Semua ini harus
  dikonfirmasi pengelola SIMAT.

Perbaikan klien yang sudah dilakukan: respons `400/422` dari endpoint token
dipetakan ke pesan kredensial generik (`401`), bukan `502`, dan `403` dari
profil tetap dihentikan tanpa upaya melewati pembatasan. Nilai access token
yang sudah berawalan `Bearer` dinormalkan agar header tidak menjadi
`Bearer Bearer <token>`.

### 8.1 Klasifikasi 403: aplikasi vs gateway

`403` dapat berasal dari dua tempat yang sangat berbeda, dan keduanya
memerlukan permintaan yang berbeda ke pengelola:

| Sumber | Ciri respons | Arti | Yang diminta |
|---|---|---|---|
| Aplikasi SIMAT | Body JSON:API (`{"errors":[...]}`), `Content-Type: application/json` | Token dikenali, tetapi role/scope/izin `client` untuk `/v1/<profile-path>` ditolak | Scope/audience token, role akun, dan hak `client=<client-id>` untuk endpoint profil |
| Gateway/WAF | Body HTML/non-JSON (mis. `<html><title>403 Forbidden</title>`), atau body kosong | Permintaan diblokir sebelum mencapai aplikasi | IP allowlist endpoint profil, aturan WAF/ModSecurity, dan header wajib |

Klien HTTP kini membaca body respons gagal (maksimal 16 KB) hanya untuk
mengklasifikasi sumbernya. Body **tidak pernah** dicatat. Log hanya memuat
label aman, misalnya:

```
[simat:profile] error=http_403 origin=api api_status=403 api_title=Forbidden content_type=application/json
[simat:profile] error=http_403 origin=gateway content_type=text/html
```

`SimatError` juga membawa `diagnostic` (`origin=...`, `api_status=...`,
`api_title=...`) agar operator dapat menyelidiki tanpa membocorkan isi respons.
Pesan pengguna dibedakan: `origin=api` → "ditolak", `origin=gateway` →
"diblokir oleh server SIMAT".

Selain itu, respons `3xx` kini **tidak diikuti** (agar Bearer token tidak
terkirim ke host lain) dan dilaporkan sebagai masalah konfigurasi path, bukan
sebagai "layanan tidak tersedia". Sebelumnya `redirect: "error"` membuat
redirect tersamar sebagai kegagalan jaringan.

### 8.2 Alat diagnosa manual

Tersedia `npm run simat:diagnose` untuk memeriksa `/v1/<profile-path>` dengan token asli
tanpa menyimpan atau mencetaknya.

```powershell
cd backend
$env:SIMAT_PROBE_TOKEN = "<access token dari Postman>"
npm run simat:diagnose
Remove-Item Env:SIMAT_PROBE_TOKEN
```

Token dibaca dari environment (bukan argumen) agar tidak muncul di daftar
proses/riwayat perintah. Alat ini mencetak status, `content-type`, `server`,
`www-authenticate`, durasi, dan hanya **status/title/detail** dari error
JSON:API. Untuk respons sukses, alat hanya mencetak ada/tidaknya field
(`data.id`, `nama`, `email`, `prodi`, `status`, `type`, `thumbnail`), bukan
nilainya. Kesimpulannya langsung menyebut apakah `403` berasal dari aplikasi
atau gateway.

`SIMAT_ENABLED` tetap `false`. Nilai `SIMAT_PRODI_INFORMATIKA`,
`SIMAT_ALLOWED_STATUS`, dan `SIMAT_EXPECTED_TYPE` diisi pada konfigurasi lokal
(tidak dipublikasikan di repo) dan hanya boleh dipakai setelah pengelola
mengonfirmasi kontrak profil dan memberikan akses resmi.

Hasil verifikasi lokal: `npm run build` lulus; pengujian HTTP client dan
validasi 31/31 lulus; pengujian proxy foto 9/9 lulus. Pengujian yang memerlukan
fixture database tidak dijalankan agar database utama tidak berubah.

## 9. Uji login HTTP asli di lingkungan pengujian terpisah

Aktivasi ini hanya berlaku pada `backend/.env.web-test` (database
`repository_skripsi_ftunira_test`), bukan database utama. `SIMAT_ENABLED=true`
dan `SIMAT_MODE=http` dipakai untuk menguji NIM + password SIMAT asli. Password
dan token SIMAT tidak pernah ditulis ke file, log, atau database.

### 9.1 Perilaku saat `/v1/<profile-path>` masih 403

1. `POST /v1/<token-path>` dengan `username` (NIM), `password`, dan `client=<client-id>`
   dikirim ke `https://simat.example.test`.
2. Bila token diperoleh tetapi `GET /v1/<profile-path>` gagal (mis. 403), backend membalas
   **HTTP 424** dengan pesan:
   `Autentikasi SIMAT berhasil, tetapi profil mahasiswa belum dapat diverifikasi.`
3. Tidak ada JWT/sesi Repository, tidak ada baris `users`/`mahasiswa` baru, dan
   tidak ada profil dummy. Token SIMAT hanya hidup di memori satu request.
4. Frontend menampilkan pesan tersebut sebagai peringatan
   **Profil belum terverifikasi**, lalu mengosongkan kolom password.
5. Login lokal Mahasiswa, Kaprodi, dan Tendik tetap berfungsi; dashboard dan
   fitur Repository tidak terpengaruh.

### 9.2 Langkah menjalankan

```powershell
# 1. Siapkan database pengujian (lewati bila sudah pernah dijalankan)
#    Sekaligus mengisi akun lokal Tendik/Kaprodi dari konfigurasi lokal.
#    Password akun uji tidak dipublikasikan di dokumentasi ini.
.\setup-web-test.ps1

# 2. Terminal 1 - backend (memuat backend/.env.web-test)
.\run-web-test-backend.ps1

# 3. Terminal 2 - frontend web
.\run-web-test-frontend.ps1
```

Buka `http://localhost:5173/login`, pilih peran **Mahasiswa**, metode
**SIMAT UNIRA**, lalu masukkan NIM dan password SIMAT asli. Untuk role
Kaprodi/Tendik gunakan metode **Akun Lokal**.

Cek kesiapan backend:

```powershell
Invoke-RestMethod http://localhost:3000/api/auth/simat/config
# enabled=True, mode=http
```

### 9.3 Kembali ke mode simulasi

Ubah `SIMAT_MODE=mock` pada `backend/.env.web-test`, lalu jalankan ulang
`.\run-web-test-backend.ps1`. Database pengujian tidak berubah.

### 9.4 Setelah 403 diselesaikan

`SIMAT_PRODI_INFORMATIKA` pada `.env.web-test` diisi dengan kode prodi resmi
sesuai konfigurasi lokal (tidak dipublikasikan di repo). Bila pada lingkungan
lain masih `INFORMATIKA-MOCK`, ubah ke kode prodi resmi agar validasi profil
menerima akun Informatika. Pengambilan profil tetap dipertahankan dan otomatis
dipakai kembali tanpa perubahan kode.

## 10. Integrasi mobile Flutter (Stage 2)

Hanya role **Mahasiswa** yang dapat memilih metode login. Kaprodi dan Tendik
tetap memakai akun lokal Repository.

- Aplikasi memanggil `GET /api/auth/simat/config` untuk mengetahui kesiapan
  fitur, lalu `POST /api/auth/simat/login` dengan `{ nim, password }`.
  Flutter tidak pernah memanggil API SIMAT secara langsung.
- Respons yang ditangani: `200` (sesi Repository dibuat), `202` (menunggu
  verifikasi Tendik), `424` (profil belum dapat diverifikasi), dan `403`
  (perlu peninjauan Tendik). Kredensial salah tetap menjadi pesan
  `NIM atau password SIMAT salah.`
- Password dan token SIMAT tidak pernah disimpan. Hanya JWT Repository yang
  disimpan di `flutter_secure_storage`; profil non-rahasia disimpan di
  `SharedPreferences`.
- Halaman profil menampilkan nama, NIM, email, program studi, angkatan, status
  akademik, metode login, dan badge **Terverifikasi SIMAT UNIRA**. Nama, NIM,
  dan program studi dari SIMAT tidak dapat diubah dari aplikasi. Peminatan,
  skripsi, dan pemetaan tetap bersumber dari database Repository.

Pengujian:

```powershell
cd frontend/mobile
flutter analyze
flutter test
```

Menjalankan di HP Android lewat USB (backend uji di port 3000):

```powershell
cd frontend/mobile
adb devices -l
adb -d reverse tcp:3000 tcp:3000
flutter run -d (adb -d get-serialno) --dart-define=API_BASE_URL=http://127.0.0.1:3000
```

Untuk emulator, ganti menjadi `--dart-define=API_BASE_URL=http://10.0.2.2:3000`.
