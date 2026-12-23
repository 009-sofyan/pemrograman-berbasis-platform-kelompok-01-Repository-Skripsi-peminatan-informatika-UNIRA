# Integrasi Login SIMAT

Status: **Penautan identitas SIMAT persisten + alur permintaan/persetujuan
Tendik sudah diimplementasikan dan diuji pada database uji
(`repository_skripsi_ftunira_test`). Mode HTTP asli hanya diaktifkan pada
lingkungan pengujian terpisah (`backend/.env.web-test`). Endpoint profil masih
403 sehingga sesi Repository belum dapat diterbitkan.** Aktivasi dan migrasi
database utama tetap menunggu izin tertulis, penyelesaian akses profil dari
pengelola SIMAT UNIRA, dan eksekusi manual oleh operator.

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
- Login SIMAT **hanya** mengotorisasi akun yang sudah memiliki tautan
  persisten di `user_auth_providers` (`provider = 'simat'`,
  `provider_user_id = NIM`). Kecocokan `mahasiswa.nim` atau `users.email`
  **tidak pernah** menautkan atau membuat sesi secara otomatis. Akun yang sudah
  tertaut juga wajib memiliki `mahasiswa.nim` yang sama dengan NIM SIMAT; bila
  berbeda, login ditolak **HTTP 403** untuk peninjauan Tendik tanpa menerbitkan
  sesi.
- Deduplikasi permintaan penautan bersifat transaksional: satu akun hanya
  memiliki satu permintaan `PENDING` aktif. Bila akun yang sama login dengan
  identitas SIMAT lain saat masih ada `PENDING`, permintaan baru tidak dibuat
  dan login diarahkan ke peninjauan Tendik. Pemilihan permintaan `PENDING`
  untuk persetujuan registrasi memakai baris terbaru secara deterministik
  (`ORDER BY id DESC`).
- Persetujuan registrasi akun SIMAT selalu memakai `simat_program_studi` dari
  snapshot permintaan SIMAT sebagai `program_studi` mahasiswa dan
  `claim_program_studi`; isian `programStudi` pada body pengajuan Tendik tidak
  dapat menimpa snapshot resmi tersebut.
- Bila belum ada tautan, login SIMAT membuat/memakai ulang baris
  `simat_link_requests` berstatus `PENDING` dan mengembalikan **HTTP 202**
  untuk akun baru atau **HTTP 403** untuk akun lama/konflik sampai Tendik
  memutuskan. Konflik (email SIMAT milik akun lain, NIM sudah diklaim akun
  lain, role/status tidak sesuai, permintaan ditolak) tetap dicatat sebagai
  permintaan agar terlihat Tendik; endpoint persetujuan menolak konflik secara
  transaksional.
- Akun baru dari SIMAT dibuat `PENDING_VERIFICATION` tanpa sesi akses dan tanpa
  baris `mahasiswa`, memakai password acak (hash bcrypt) yang tidak diketahui.
  Persetujuan Tendik (lewat antrean penautan SIMAT atau antrean registrasi yang
  mewajibkan NIM cocok) mengaktifkan akun, membuat baris `mahasiswa`, dan
  menautkan provider secara transaksional.
- Penolakan memperbarui permintaan menjadi `REJECTED` beserta alasan, peninjau,
  dan waktu. Akun lama yang aktif tetap `ACTIVE` dan tetap dapat login lokal;
  akun baru yang terkait ikut menjadi `REJECTED`.
- Endpoint Tendik khusus role `tendik`:
  - `GET /api/tendik/tautan-simat` - filter `status`/`q`, paginasi, dan
    `counts` per status.
  - `POST /api/tendik/tautan-simat/:id/setujui` - validasi role mahasiswa,
    status, NIM, email, dan keunikan provider lalu membuat tautan.
  - `POST /api/tendik/tautan-simat/:id/tolak` - wajib `alasan` (3-500 karakter).
- Perubahan data mahasiswa Tendik (`PUT /api/mahasiswa/:id`) berjalan dalam
  transaksi dengan penguncian baris `users`, `mahasiswa`, dan tautan provider.
  Nama, email, NIM, dan program studi milik akun yang tertaut SIMAT ditolak
  dengan **HTTP 409** (`tidak dapat diubah`), sedangkan `peminatan` tetap dapat
  diperbarui.
- Klien HTTP SIMAT membaca body secara streaming dengan batas ukuran: respons
  sukses maksimal 512 KB (kelebihan -> `malformed`/502 dan koneksi
  dibatalkan), body error maksimal 16 KB hanya untuk klasifikasi
  aplikasi/gateway. Gagal membaca body (mis. timeout) dipetakan ke
  `unavailable`/503.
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
- Badge SIMAT pada daftar/dashboard mahasiswa web dan mobile mengikuti mode
  koneksi serta sumber identitas (`identitySource`): mode `mock` selalu
  **Mode Simulasi**; **Terverifikasi SIMAT UNIRA** hanya untuk identitas
  snapshot SIMAT pada mode `http`; akun tertaut tanpa snapshot sah ditandai
  **Tertaut SIMAT**; akun lokal ditandai **Akun Lokal**. Bila mode belum
  diketahui pada identitas snapshot SIMAT, badge memakai label netral
  **Identitas SIMAT**.
- Overlay profil lokal tidak menimpa identitas SIMAT saat
  `identityLocked`/`simatVerified` true.
- Dashboard Tendik menampilkan antrean **Penautan Identitas SIMAT** (filter
  status/pencarian, paginasi, ringkasan profil SIMAT dan akun tujuan, badge
  akun baru/lama, modal setujui/tolak dengan alasan).
- Mobile Flutter menambahkan halaman dan ringkasan dashboard Tendik untuk
  antrean yang sama (`GET /api/tendik/tautan-simat`, setujui, tolak).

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

## 4. Skema persisten penautan SIMAT (sudah ada di DB uji)

Migrasi Drizzle `backend/drizzle/0005_perpetual_zuras.sql` (tabel
`user_auth_providers` dan `simat_link_requests`) dan
`backend/drizzle/0006_old_the_executioner.sql` (menambahkan kolom snapshot
`simat_thumbnail` secara idempoten) beserta snapshot dan entri `_journal.json`
sudah dibuat dan **hanya dijalankan pada database
`repository_skripsi_ftunira_test`**. Database utama belum dimigrasi.

Tabel `user_auth_providers`:

- `id`, `user_id`, `provider`, `provider_user_id`, `linked_at`,
  `last_verified_at`, `verified_by`.
- Unik `(user_id, provider)` dan `(provider, provider_user_id)`.
- FK `user_id` → `users.id` (`ON DELETE CASCADE`); `verified_by` → `users.id`
  (`ON DELETE SET NULL`).

Tabel `simat_link_requests` menyimpan antrean penautan:

- Identitas SIMAT terverifikasi: `provider`, `provider_user_id` (NIM), snapshot
  `simat_nama`, `simat_email`, `simat_program_studi`, `simat_status_akademik`,
  dan `simat_thumbnail` (dari migrasi `0006`).
- Target `target_user_id`, `is_new_account`, `status`
  (`PENDING`/`APPROVED`/`REJECTED`), `requested_at`, `reviewed_by`,
  `reviewed_at`, `reject_reason`.
- Unik per `(provider, provider_user_id)` agar login berulang memakai ulang
  permintaan yang sama; indeks status dan target untuk antrean Tendik.
- Aturan "satu akun hanya satu `PENDING`" ditegakkan di dalam transaksi
  aplikasi (penguncian baris), sehingga **tidak memerlukan migrasi tambahan
  (`0007`)**. Unique index bersyarat MySQL tidak dipakai agar tidak mengubah
  `0005`/`0006` dan tetap kompatibel dengan data lama.

Aturan pengisian:

- `provider = 'simat'`, `provider_user_id = NIM` tervalidasi.
- Baris `user_auth_providers` hanya dibuat saat Tendik menyetujui permintaan
  (transaksional, `verified_by` diisi Tendik). Login SIMAT berikutnya
  memverifikasi ulang profil ke SIMAT, memperbarui `last_verified_at`, lalu
  menerbitkan sesi.
- Tidak ada backfill/auto-link dari email atau NIM lama.
- Password SIMAT, access token, dan refresh token tidak pernah disimpan di
  kolom/tabel mana pun.
- Role/status pengguna lokal tidak diubah oleh penautan; akun baru tetap
  melalui verifikasi Tendik.

## 5. Batasan saat ini

- Mobile Flutter sudah terintegrasi untuk role **Mahasiswa** (Stage 2):
  login NIM + password lewat backend Repository, profil SIMAT, dan badge
  verifikasi. Kaprodi/Tendik tetap memakai akun lokal; Tendik memiliki antrean
  penautan SIMAT di web dan mobile.
- Database utama belum menjalankan migrasi `0005_perpetual_zuras.sql`; data
  tautan SIMAT belum ada di sana dan tidak boleh di-backfill otomatis.
- `POST /v1/<token-path>` sudah diuji dengan kredensial asli pada lingkungan
  pengujian. `GET /v1/<profile-path>` masih 403 sehingga login berhenti dengan pesan
  "Autentikasi SIMAT berhasil, tetapi profil mahasiswa belum dapat
  diverifikasi." dan tidak menerbitkan sesi Repository.
- Konflik email yang belum diselesaikan tetap memblokir persetujuan Tendik
  (409) sampai akun/email dikoreksi atau permintaan ditolak; tidak ada akses
  yang diberikan otomatis.

## 6. Pengujian

```powershell
# Backend - WAJIB memakai DB_NAME=repository_skripsi_ftunira_test (dan koneksi
# dari .env.web-test); saat NODE_ENV=test modul DB menolak nama database lain.
cd backend
npm run build
npm run test:simat
npm test

cd ../frontend/web
npm run typecheck
npm run build

cd ../frontend/mobile
flutter analyze
flutter test
```

Hasil terakhir (23 Desember 2026, database uji):

- Backend `npm run build` lulus.
- `npm run test:simat` **87/87 lulus** (termasuk 16 tes integrasi
  `test/simat-link.test.ts`: akses Tendik, konflik NIM/email, penautan akun
  lama, akun baru, login berulang, constraint unik, validasi NIM tautan
  persisten, deduplikasi `PENDING`, perlindungan identitas tertaut, approval
  memakai snapshot prodi SIMAT, serta streaming/batas ukuran HTTP client).
- `npm test` **142 tes: 140 lulus, 0 gagal, 2 dilewati** (2 tes dilewati karena
  fixture draft/final database uji tidak tersedia; bukan kegagalan). Guard
  database (`NODE_ENV=test` + `DB_NAME` non-test) dan fixture PDF dummy ikut
  terverifikasi.
- Web `npm run typecheck` dan `npm run build` lulus.
- Mobile `flutter analyze` tanpa isu dan `flutter test` **46/46 lulus**,
  termasuk tes API antrean/setujui/tolak tautan SIMAT dan badge mode/sumber
  identitas.

## 7. Rollout database utama (manual, BELUM dijalankan)

Jangan menjalankan langkah ini tanpa persetujuan dan tanpa backup. Semua
pengujian di atas hanya memakai `repository_skripsi_ftunira_test`; `backend/.env`
utama tetap `DB_NAME=repository_skripsi_ftUnira`, `SIMAT_ENABLED=false`,
`SIMAT_MODE=http`, `SIMAT_PHOTO_ENABLED=false`.

1. Pastikan tidak ada koneksi aplikasi yang menulis ke database utama dan buat
   backup penuh database `repository_skripsi_ftUnira` (dump/restore teruji).
2. Konfirmasi ulang `DB_NAME` pada konfigurasi yang akan dipakai. Jangan
   menyalin `.env.web-test` ke `.env` utama dan jangan mengubah konfigurasi
   utama secara otomatis.
3. Jalankan migrasi hanya ke database utama secara eksplisit setelah backup:
   `npm run db:migrate` (atau perintah Drizzle migrate yang dipakai proyek)
   dari `backend/`, lalu verifikasi tabel `user_auth_providers` dan
   `simat_link_requests` (termasuk kolom `simat_thumbnail` dari `0006`) beserta
   unique index-nya. Tidak ada migrasi `0007` yang diperlukan.
4. Tidak perlu backfill: tautan lama sengaja tidak dibuat otomatis. Akun lama
   tetap login lokal; penautan SIMAT dibuat melalui permintaan dan persetujuan
   Tendik.
5. Pertahankan `SIMAT_ENABLED=false` sampai izin tertulis dan akses
   `GET /v1/<profile-path>` dari pengelola SIMAT tersedia. Setelah itu uji satu
   akun terlebih dahulu, pantau log tanpa kredensial/token, baru aktifkan
   `SIMAT_ENABLED=true` (dan `SIMAT_PHOTO_ENABLED=true` hanya bila disetujui).
6. Rollback: hentikan aplikasi, pulihkan backup penuh bila diperlukan; tabel
   baru tidak mengubah data lama sehingga penghapusan tabel hanya dilakukan
   dengan persetujuan operator.
7. Uji ulang login lokal Mahasiswa/Kaprodi/Tendik, antrean Tendik, login SIMAT
   akun tertaut, penolakan, dan akses lintas role setelah aktivasi.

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
