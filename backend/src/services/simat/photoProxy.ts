import { getSimatConfig } from "../../config/simat.js";

/**
 * Proxy foto SIMAT.
 *
 * Aturan keamanan:
 * - Hanya path relatif dari klaim SIMAT yang sudah divalidasi yang diterima;
 *   tidak pernah URL dari klien.
 * - Host tujuan selalu berasal dari SIMAT_PHOTO_BASE_URL (atau SIMAT_BASE_URL),
 *   dengan protokol HTTPS (HTTP lokal hanya bila diizinkan eksplisit di luar
 *   production). Redirect tidak diikuti agar tidak terjadi SSRF.
 * - Content-Type wajib gambar yang dikenal dan harus cocok dengan magic bytes.
 * - Ukuran maksimum 512 KB dan waktu tunggu mengikuti SIMAT_TIMEOUT_MS.
 * - Cache internal maksimal satu jam; kegagalan tidak pernah di-cache.
 * - Log hanya tahapan/status/kategori error, tanpa URL atau data pengguna.
 */
export const SIMAT_PHOTO_MAX_BYTES = 512 * 1024;
const CACHE_TTL_MS = 60 * 60 * 1000;
const CACHE_MAX_ENTRIES = 100;

export const ALLOWED_SIMAT_PHOTO_MIME_TYPES = [
  "image/jpeg",
  "image/png",
  "image/gif",
  "image/webp",
] as const;

export type SimatPhotoMimeType =
  (typeof ALLOWED_SIMAT_PHOTO_MIME_TYPES)[number];

export interface SimatPhoto {
  body: Buffer;
  contentType: SimatPhotoMimeType;
}

interface CachedPhoto extends SimatPhoto {
  expiresAt: number;
}

const cache = new Map<string, CachedPhoto>();

function logSimatPhoto(message: string): void {
  // Hanya tahapan, status HTTP, atau kategori error. Tidak pernah URL foto,
  // NIM, atau isi gambar.
  console.info(`[simat:photo] ${message}`);
}

function isAllowedMimeType(value: string): value is SimatPhotoMimeType {
  return (ALLOWED_SIMAT_PHOTO_MIME_TYPES as readonly string[]).includes(value);
}

const PNG_SIGNATURE = Buffer.from([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
]);
const JPEG_SIGNATURE = Buffer.from([0xff, 0xd8, 0xff]);
const GIF87_SIGNATURE = Buffer.from("GIF87a", "ascii");
const GIF89_SIGNATURE = Buffer.from("GIF89a", "ascii");
const WEBP_RIFF_SIGNATURE = Buffer.from("RIFF", "ascii");
const WEBP_FORMAT_SIGNATURE = Buffer.from("WEBP", "ascii");

/**
 * Mendeteksi tipe gambar dari magic bytes. Ekstensi maupun Content-Type
 * respons tidak pernah dipercaya sendirian.
 */
export function detectImageMimeType(
  buffer: Buffer
): SimatPhotoMimeType | null {
  if (buffer.length >= 8 && buffer.subarray(0, 8).equals(PNG_SIGNATURE)) {
    return "image/png";
  }

  if (
    buffer.length >= 3 &&
    buffer.subarray(0, 3).equals(JPEG_SIGNATURE)
  ) {
    return "image/jpeg";
  }

  if (
    buffer.length >= 6 &&
    (buffer.subarray(0, 6).equals(GIF87_SIGNATURE) ||
      buffer.subarray(0, 6).equals(GIF89_SIGNATURE))
  ) {
    return "image/gif";
  }

  if (
    buffer.length >= 12 &&
    buffer.subarray(0, 4).equals(WEBP_RIFF_SIGNATURE) &&
    buffer.subarray(8, 12).equals(WEBP_FORMAT_SIGNATURE)
  ) {
    return "image/webp";
  }

  return null;
}

function photoBaseUrl(): URL | null {
  const config = getSimatConfig();

  if (!config.photoEnabled) return null;

  // Foto boleh memakai host terpisah; bila tidak diisi, gunakan host API.
  const raw = config.photoBaseUrl || config.baseUrl;

  if (!raw) return null;

  let base: URL;

  try {
    base = new URL(raw);
  } catch {
    return null;
  }

  const secure =
    base.protocol === "https:" ||
    (base.protocol === "http:" && config.allowInsecureHttp);

  if (!secure) return null;

  if (!base.hostname || base.username || base.password) return null;

  return base;
}

/**
 * Mengubah path foto relatif SIMAT menjadi URL tujuan yang aman. Nilai absolut,
 * `..`, backslash, dan host lain selalu ditolak.
 */
export function resolveSimatPhotoTarget(
  thumbnail: string | null | undefined
): string | null {
  const base = photoBaseUrl();

  if (!base || !thumbnail) return null;

  const rawPath = thumbnail.trim().replace(/\\/g, "/");

  if (
    !rawPath ||
    rawPath.includes("..") ||
    /^[a-z][a-z0-9+.-]*:\/\//i.test(rawPath) ||
    rawPath.startsWith("//")
  ) {
    return null;
  }

  const cleanPath = rawPath.replace(/^\/+/, "");

  if (!cleanPath) return null;

  const encodedPath = cleanPath
    .split("/")
    .filter((segment) => segment.length > 0)
    .map((segment) => encodeURIComponent(segment))
    .join("/");

  if (!encodedPath) return null;

  let resolved: URL;

  try {
    resolved = new URL(
      `${base.toString().replace(/\/+$/, "")}/${encodedPath}`
    );
  } catch {
    return null;
  }

  if (
    resolved.protocol !== base.protocol ||
    resolved.host !== base.host
  ) {
    return null;
  }

  return resolved.toString();
}

function pruneCache(now: number): void {
  for (const [key, entry] of cache) {
    if (entry.expiresAt <= now) cache.delete(key);
  }

  while (cache.size >= CACHE_MAX_ENTRIES) {
    const oldest = cache.keys().next().value;

    if (oldest === undefined) break;

    cache.delete(oldest);
  }
}

async function readBodyWithLimit(
  response: Response
): Promise<Buffer | null> {
  if (!response.body) return null;

  const reader = response.body.getReader();
  const chunks: Buffer[] = [];
  let total = 0;

  try {
    for (;;) {
      const { done, value } = await reader.read();

      if (done) break;
      if (!value) continue;

      total += value.byteLength;

      if (total > SIMAT_PHOTO_MAX_BYTES) {
        await reader.cancel();
        return null;
      }

      chunks.push(Buffer.from(value));
    }
  } catch {
    return null;
  }

  return Buffer.concat(chunks, total);
}

/**
 * Mengambil foto SIMAT dengan validasi penuh. Mengembalikan null untuk semua
 * kegagalan agar pemanggil dapat membalas 404 tanpa membocorkan detail.
 */
export async function fetchSimatPhoto(
  thumbnail: string | null | undefined
): Promise<SimatPhoto | null> {
  const target = resolveSimatPhotoTarget(thumbnail);

  if (!target) return null;

  const now = Date.now();
  const cached = cache.get(target);

  if (cached && cached.expiresAt > now) {
    return { body: cached.body, contentType: cached.contentType };
  }

  if (cached) cache.delete(target);

  const config = getSimatConfig();
  const signal = AbortSignal.timeout(config.timeoutMs);

  logSimatPhoto("request");

  let response: Response;

  try {
    response = await fetch(target, {
      method: "GET",
      headers: { Accept: "image/*" },
      signal,
      redirect: "error",
      cache: "no-store",
      referrerPolicy: "no-referrer",
    });
  } catch {
    logSimatPhoto(signal.aborted ? "error=timeout" : "error=unavailable");
    return null;
  }

  logSimatPhoto(`response status=${response.status}`);

  if (!response.ok) {
    logSimatPhoto("error=http_status");
    return null;
  }

  const rawContentType = response.headers.get("content-type") ?? "";
  const contentType =
    rawContentType.split(";")[0]?.trim().toLowerCase() ?? "";

  if (!isAllowedMimeType(contentType)) {
    logSimatPhoto("error=content_type");
    return null;
  }

  const declaredLength = Number(
    response.headers.get("content-length") ?? ""
  );

  if (
    Number.isFinite(declaredLength) &&
    declaredLength > SIMAT_PHOTO_MAX_BYTES
  ) {
    logSimatPhoto("error=too_large");
    return null;
  }

  const body = await readBodyWithLimit(response);

  if (!body || body.length === 0 || body.length > SIMAT_PHOTO_MAX_BYTES) {
    logSimatPhoto("error=body");
    return null;
  }

  const detected = detectImageMimeType(body);

  if (!detected || detected !== contentType) {
    logSimatPhoto("error=magic_bytes");
    return null;
  }

  pruneCache(now);
  cache.set(target, {
    body,
    contentType: detected,
    expiresAt: now + CACHE_TTL_MS,
  });

  return { body, contentType: detected };
}

/** Hanya untuk pengujian: mengosongkan cache internal foto. */
export function clearSimatPhotoCacheForTesting(): void {
  cache.clear();
}
