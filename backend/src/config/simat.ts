import { isProduction } from "./env.js";

/**
 * Konfigurasi integrasi SIMAT untuk login mahasiswa Informatika.
 *
 * Nilai sensitif (password/token) TIDAK pernah dibaca dari sini dan tidak
 * pernah disimpan. Semua konfigurasi diambil dari environment agar kode prodi
 * dan nilai status dapat disesuaikan setelah dikonfirmasi pengelola SIMAT.
 *
 * PENTING: kode program studi Informatika sengaja TIDAK memiliki nilai default.
 * Selama `SIMAT_PRODI_INFORMATIKA` kosong, login SIMAT ditolak agar sistem tidak
 * mengasumsikan kode tertentu (mis. 52).
 */

export type SimatMode = "mock" | "http";

export interface SimatConfig {
  enabled: boolean;
  mode: SimatMode;
  baseUrl: string;
  clientId: string;
  /** Path endpoint profil resmi, default `/v1/saya`. */
  profilePath: string;
  timeoutMs: number;
  /** Daftar kode/nama program studi Informatika yang diizinkan. */
  prodiInformatika: string[];
  /** Nama program studi yang disimpan saat membuat klaim akun baru. */
  prodiNama: string;
  /** Daftar nilai status akademik yang diizinkan (huruf kecil). */
  allowedStatuses: string[];
  expectedType: string;
  allowInsecureHttp: boolean;
  /** Foto SIMAT hanya dipakai bila aksesnya sudah diizinkan resmi. */
  photoEnabled: boolean;
  /** Basis URL untuk mengubah path foto relatif SIMAT menjadi URL publik. */
  photoBaseUrl: string;
}

function readBoolean(name: string, fallback: boolean): boolean {
  const raw = process.env[name]?.trim().toLowerCase();

  if (!raw) return fallback;

  return raw === "true" || raw === "1" || raw === "yes";
}

function readPositiveInt(name: string, fallback: number): number {
  const raw = process.env[name]?.trim();

  if (!raw) return fallback;

  const value = Number(raw);

  if (!Number.isInteger(value) || value <= 0) {
    throw new Error(`${name} harus berupa bilangan bulat positif`);
  }

  return value;
}

function readList(name: string): string[] {
  return (process.env[name] ?? "")
    .split(",")
    .map((item) => item.trim())
    .filter((item) => item.length > 0);
}

function readPath(name: string, fallback: string): string {
  const raw = (process.env[name] ?? "").trim() || fallback;
  const normalized = raw.startsWith("/") ? raw : `/${raw}`;

  return normalized.replace(/\/+$/, "") || fallback;
}

/**
 * Mode hanya dianggap mock bila nilainya benar-benar "mock". Nilai lain
 * (termasuk salah ketik) diarahkan ke http agar tidak diam-diam mengaktifkan
 * data fiktif. Nilai yang tidak valid tetap ditolak saat startup oleh
 * `validateSimatConfig`.
 */
function readMode(): SimatMode {
  // Default http agar tidak pernah diam-diam memakai data fiktif. Mode mock
  // harus diminta secara eksplisit untuk automated testing/pengujian lokal.
  const raw = (process.env.SIMAT_MODE ?? "http").trim().toLowerCase();

  return raw === "mock" ? "mock" : "http";
}

export function getSimatConfig(): SimatConfig {
  const mode = readMode();

  return {
    enabled: readBoolean("SIMAT_ENABLED", false),
    mode,
    baseUrl: (process.env.SIMAT_BASE_URL ?? "")
      .trim()
      .replace(/\/+$/, ""),
    clientId: (process.env.SIMAT_CLIENT ?? "simat").trim() || "simat",
    profilePath: readPath("SIMAT_PROFILE_PATH", "/v1/saya"),
    timeoutMs: readPositiveInt("SIMAT_TIMEOUT_MS", 8000),
    prodiInformatika: readList("SIMAT_PRODI_INFORMATIKA"),
    prodiNama:
      (process.env.SIMAT_PRODI_NAMA ?? "Informatika").trim() || "Informatika",
    allowedStatuses: readList("SIMAT_ALLOWED_STATUS").map((item) =>
      item.toLowerCase()
    ),
    // Sengaja tanpa default: nilai tipe akun resmi harus dikonfirmasi
    // pengelola SIMAT. Selama kosong, login SIMAT dianggap belum siap.
    expectedType: (process.env.SIMAT_EXPECTED_TYPE ?? "").trim().toLowerCase(),
    // HTTP tanpa TLS hanya diizinkan di luar production dan harus diminta
    // secara eksplisit. Ini dipakai untuk mock server lokal saat pengujian.
    allowInsecureHttp:
      readBoolean("SIMAT_ALLOW_INSECURE_HTTP", false) && !isProduction,
    photoEnabled: readBoolean("SIMAT_PHOTO_ENABLED", false),
    photoBaseUrl: (process.env.SIMAT_PHOTO_BASE_URL ?? "")
      .trim()
      .replace(/\/+$/, ""),
  };
}

/**
 * Menandai apakah login SIMAT siap menerima permintaan. Dipakai endpoint
 * konfigurasi agar frontend dapat menyembunyikan tombol bila belum aktif.
 *
 * Semua syarat bersifat wajib dan fail-closed: tanpa daftar prodi, daftar
 * status akademik, atau alamat API yang sah, login tidak akan ditawarkan.
 */
export function isSimatLoginReady(): boolean {
  const config = getSimatConfig();

  if (!config.enabled) return false;

  // Data fiktif hanya untuk automated testing, tidak pernah di production.
  if (isProduction && config.mode === "mock") return false;

  if (config.prodiInformatika.length === 0) return false;
  if (config.allowedStatuses.length === 0) return false;
  if (!config.expectedType) return false;
  if (config.mode === "http" && !config.baseUrl) return false;

  return true;
}

/**
 * Validasi konfigurasi SIMAT saat startup. Dipanggil dari `index.ts` agar
 * kesalahan konfigurasi tidak menunggu request login pertama.
 *
 * Tidak semua nilai wajib diisi saat integrasi belum diaktifkan. Pemeriksaan
 * hanya dilakukan bila `SIMAT_ENABLED=true`.
 */
export function validateSimatConfig(): void {
  const rawMode = (process.env.SIMAT_MODE ?? "http").trim().toLowerCase();

  if (rawMode !== "mock" && rawMode !== "http") {
    throw new Error("SIMAT_MODE harus 'mock' atau 'http'");
  }

  const config = getSimatConfig();

  if (!config.enabled) return;

  if (isProduction && config.mode === "mock") {
    throw new Error(
      "SIMAT_MODE=mock tidak diizinkan di production. Data fiktif hanya untuk pengujian."
    );
  }

  if (!/^\/[A-Za-z0-9/_-]*$/.test(config.profilePath)) {
    throw new Error("SIMAT_PROFILE_PATH tidak valid");
  }

  if (config.mode === "http") {
    if (!config.baseUrl) {
      throw new Error(
        "SIMAT_BASE_URL wajib diisi ketika SIMAT_MODE=http"
      );
    }

    let url: URL;

    try {
      url = new URL(config.baseUrl);
    } catch {
      throw new Error("SIMAT_BASE_URL tidak valid");
    }

    if (url.protocol !== "https:" && !config.allowInsecureHttp) {
      throw new Error("SIMAT_BASE_URL harus menggunakan HTTPS");
    }
  }

  if (config.photoEnabled) {
    const base = config.photoBaseUrl || config.baseUrl;

    if (!base) {
      throw new Error(
        "SIMAT_PHOTO_BASE_URL atau SIMAT_BASE_URL wajib diisi ketika foto SIMAT diaktifkan"
      );
    }

    let photoUrl: URL;

    try {
      photoUrl = new URL(base);
    } catch {
      throw new Error("SIMAT_PHOTO_BASE_URL tidak valid");
    }

    if (photoUrl.protocol !== "https:" && !config.allowInsecureHttp) {
      throw new Error("SIMAT_PHOTO_BASE_URL harus menggunakan HTTPS");
    }
  }
}
