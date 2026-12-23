import { getSimatConfig } from "../../config/simat.js";
import {
  SIMAT_IDENTITY_MESSAGE,
  SimatError,
  type SimatClient,
  type SimatProfile,
  type SimatTokens,
} from "./types.js";

function asRecord(value: unknown): Record<string, unknown> | null {
  return typeof value === "object" && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : null;
}

function readString(
  source: Record<string, unknown> | null,
  key: string
): string | null {
  const value = source?.[key];

  if (typeof value === "string" && value.trim().length > 0) {
    return value.trim();
  }

  if (typeof value === "number" && Number.isFinite(value)) {
    return String(value);
  }

  return null;
}

const MAX_RESPONSE_BYTES = 512 * 1024;

/**
 * Batas pembacaan body respons gagal. Body error tetap dibaca agar dapat
 * diklasifikasi (aplikasi vs gateway), tetapi tidak pernah dicatat isinya.
 */
const MAX_ERROR_BODY_BYTES = 16 * 1024;

/**
 * Membaca body respons secara streaming sambil menghitung byte. Begitu batas
 * terlampaui, pembaca dibatalkan agar koneksi/body tidak perlu dihabiskan dan
 * tidak pernah seluruhnya tertampung di memori. Bila `exceeded` true, `text`
 * hanya berisi potongan sampai batas untuk kebutuhan klasifikasi error.
 */
async function readBodyTextWithLimit(
  response: Response,
  maxBytes: number
): Promise<{ text: string; exceeded: boolean }> {
  const body = response.body;

  if (!body) {
    return { text: "", exceeded: false };
  }

  const reader = body.getReader();
  const chunks: Buffer[] = [];
  let total = 0;
  let exceeded = false;

  try {
    while (true) {
      const { done, value } = await reader.read();

      if (done) break;
      if (!value || value.byteLength === 0) continue;

      const remaining = maxBytes - total;

      if (value.byteLength > remaining) {
        if (remaining > 0) {
          chunks.push(Buffer.from(value.subarray(0, remaining)));
          total += remaining;
        }

        exceeded = true;

        try {
          await reader.cancel();
        } catch {
          // Diabaikan: stream mungkin sudah ditutup oleh runtime.
        }

        break;
      }

      chunks.push(Buffer.from(value));
      total += value.byteLength;
    }
  } finally {
    try {
      reader.releaseLock();
    } catch {
      // Diabaikan: lock sudah dilepas saat stream dibatalkan.
    }
  }

  return {
    text: Buffer.concat(chunks).toString("utf8"),
    exceeded,
  };
}

type ErrorOrigin = "api" | "gateway" | "empty";

interface ErrorResponseInfo {
  origin: ErrorOrigin;
  apiStatus: string | null;
  apiTitle: string | null;
  contentType: string;
}

function logSimat(
  stage: "token" | "profile",
  message: string
): void {
  // Hanya tahapan, status HTTP, atau kategori error. Tidak pernah password,
  // token, NIM, email, atau isi respons.
  console.info(`[simat:${stage}] ${message}`);
}

/**
 * Merapikan label dari respons agar aman dicatat: hanya huruf/angka/tanda baca,
 * tanpa karakter kontrol, dan panjangnya dibatasi.
 */
function sanitizeLabel(value: unknown): string | null {
  const raw =
    typeof value === "string"
      ? value
      : typeof value === "number" && Number.isFinite(value)
        ? String(value)
        : null;

  if (!raw) return null;

  const cleaned = raw
    .replace(/[\u0000-\u001f\u007f]+/g, " ")
    .replace(/\s+/g, " ")
    .trim();

  return cleaned ? cleaned.slice(0, 80) : null;
}

/**
 * JSON:API mengizinkan `errors` berupa array maupun objek tunggal. Ambil error
 * pertama tanpa peduli bentuknya.
 */
/**
 * Menormalkan nilai token. Bila API mengembalikan nilai yang sudah memuat
 * skema `Bearer`, jangan menambahkan `Bearer` kedua pada header Authorization
 * (`Bearer Bearer <token>`) karena dapat ditolak sebagai kredensial tidak sah.
 */
function normalizeAccessToken(raw: string): string {
  return raw.replace(/^bearer\s+/i, "").trim();
}

function firstApiError(payload: unknown): Record<string, unknown> | null {
  const errors = asRecord(payload)?.errors;

  if (Array.isArray(errors)) return asRecord(errors[0]);

  return asRecord(errors);
}

/**
 * Hanya mengembalikan path tujuan redirect. Host dan query string tidak pernah
 * dilaporkan agar nilai sensitif yang mungkin ada di query tidak masuk ke log.
 */
function safeRedirectPath(location: string | null): string | null {
  if (!location) return null;

  try {
    return new URL(location, "https://simat.invalid").pathname;
  } catch {
    return null;
  }
}

/**
 * Klien HTTP resmi ke API SIMAT.
 *
 * Catatan keamanan:
 * - Hanya HTTPS yang diterima (HTTP lokal hanya bila diizinkan eksplisit di
 *   luar production untuk mock server pengujian).
 * - Redirect tidak diikuti agar token tidak terkirim ke host lain.
 * - Password, token, dan body respons tidak pernah dicatat ke log.
 * - Token hanya hidup di memori selama satu alur login.
 * - Ukuran respons dibatasi agar endpoint yang bermasalah tidak menghabiskan
 *   memori.
 */
export class HttpSimatClient implements SimatClient {
  async requestToken(nim: string, password: string): Promise<SimatTokens> {
    const config = getSimatConfig();
    const url = this.resolveUrl("/v1/token");
    const body = new URLSearchParams({
      username: nim,
      password,
      client: config.clientId,
    }).toString();

    logSimat("token", "request");
    const response = await this.fetchWithTimeout("token", url, {
      method: "POST",
      headers: {
        "Content-Type": "application/x-www-form-urlencoded",
        Accept: "application/vnd.api+json",
      },
      body,
    });
    logSimat("token", `response status=${response.status}`);

    await this.ensureSuccess(response, "token");

    const payload = await this.readJson(response);
    const data = asRecord(asRecord(payload)?.data);
    const attributes = asRecord(data?.attributes);
    const rawAccess =
      readString(attributes, "access") ?? readString(data, "access");
    const refreshToken =
      readString(attributes, "refresh") ?? readString(data, "refresh");

    if (!rawAccess) {
      logSimat("token", "error=malformed");
      throw new SimatError(
        "malformed",
        502,
        "Respons autentikasi SIMAT tidak memuat access token."
      );
    }

    const accessToken = normalizeAccessToken(rawAccess);

    return refreshToken
      ? { accessToken, refreshToken }
      : { accessToken };
  }

  async fetchProfile(accessToken: string): Promise<SimatProfile> {
    const config = getSimatConfig();
    const url = this.resolveUrl(config.profilePath);

    logSimat("profile", "request");
    const response = await this.fetchWithTimeout("profile", url, {
      method: "GET",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        Accept: "application/vnd.api+json",
      },
    });
    logSimat("profile", `response status=${response.status}`);

    await this.ensureSuccess(response, "profile");

    const payload = await this.readJson(response);
    const data = asRecord(asRecord(payload)?.data);
    const attributes = asRecord(data?.attributes);

    // NIM berada di `data.id`; atribut lain berada di `data.attributes`,
    // dengan fallback ke level `data` agar toleran terhadap variasi JSON:API.
    const nim = readString(data, "id") ?? readString(attributes, "id");
    const type =
      readString(attributes, "type") ?? readString(data, "type");
    const nama =
      readString(attributes, "nama") ?? readString(data, "nama");
    const email =
      readString(attributes, "email") ?? readString(data, "email");
    const prodi =
      readString(attributes, "prodi") ?? readString(data, "prodi");
    const status =
      readString(attributes, "status") ?? readString(data, "status");
    const thumbnail =
      readString(attributes, "thumbnail") ??
      readString(data, "thumbnail");

    if (!nim || !type || !nama || !email || !prodi || !status) {
      logSimat("profile", "error=malformed");
      throw new SimatError("malformed", 502, SIMAT_IDENTITY_MESSAGE);
    }

    return thumbnail
      ? { nim, type, nama, email, prodi, status, thumbnail }
      : { nim, type, nama, email, prodi, status };
  }

  private resolveUrl(path: string): string {
    const config = getSimatConfig();

    if (!config.baseUrl) {
      throw new SimatError(
        "config",
        503,
        "Konfigurasi alamat API SIMAT belum ditetapkan."
      );
    }

    let url: URL;

    try {
      url = new URL(`${config.baseUrl}${path}`);
    } catch {
      throw new SimatError(
        "config",
        503,
        "Alamat API SIMAT tidak valid."
      );
    }

    if (url.protocol === "https:") return url.toString();

    if (url.protocol === "http:" && config.allowInsecureHttp) {
      return url.toString();
    }

    throw new SimatError(
      "config",
      503,
      "Koneksi ke API SIMAT harus menggunakan HTTPS."
    );
  }

  private async fetchWithTimeout(
    stage: "token" | "profile",
    url: string,
    init: RequestInit
  ): Promise<Response> {
    const config = getSimatConfig();
    const signal = AbortSignal.timeout(config.timeoutMs);

    try {
      return await fetch(url, {
        ...init,
        signal,
        // Redirect tidak pernah diikuti agar Bearer token tidak terkirim ke
        // host lain. Respons 3xx tetap diterima (bukan dilempar sebagai
        // TypeError) supaya penyebabnya dapat dilaporkan dengan jelas.
        redirect: "manual",
        cache: "no-store",
        referrerPolicy: "no-referrer",
      });
    } catch (error) {
      if (error instanceof SimatError) throw error;

      if (signal.aborted) {
        logSimat(stage, "error=timeout");
        throw new SimatError(
          "unavailable",
          503,
          "Layanan SIMAT tidak merespons tepat waktu."
        );
      }

      logSimat(stage, "error=unavailable");
      throw new SimatError(
        "unavailable",
        503,
        "Layanan SIMAT tidak dapat dihubungi."
      );
    }
  }

  private async ensureSuccess(
    response: Response,
    context: "token" | "profile"
  ): Promise<void> {
    if (response.ok) return;

    // 3xx bukan "layanan tidak tersedia". Laporkan sebagai masalah konfigurasi
    // path agar tidak menyamarkan penyebab sebenarnya.
    if (response.status >= 300 && response.status < 400) {
      const locationPath = safeRedirectPath(
        response.headers.get("location")
      );

      logSimat(
        context,
        `error=redirect status=${response.status} location=${
          locationPath ?? "unknown"
        }`
      );

      await this.discardBody(response);

      throw new SimatError(
        "config",
        503,
        "Alamat endpoint SIMAT mengarahkan ke lokasi lain. Periksa konfigurasi path SIMAT.",
        `redirect status=${response.status} location=${locationPath ?? "unknown"}`
      );
    }

    const info = await this.classifyErrorResponse(response);
    const diagnostic = [
      `origin=${info.origin}`,
      info.apiStatus ? `api_status=${info.apiStatus}` : null,
      info.apiTitle ? `api_title=${info.apiTitle}` : null,
      info.contentType ? `content_type=${info.contentType}` : null,
    ]
      .filter((part): part is string => part !== null)
      .join(" ");

    // `origin` membedakan penolakan oleh aplikasi SIMAT (JSON:API) dari
    // pemblokiran oleh Apache/WAF/IP allowlist (HTML/non-JSON). Hanya label
    // aman yang dicatat; body tidak pernah ditulis ke log.
    logSimat(context, `error=http_${response.status} ${diagnostic}`);

    if (response.status === 401) {
      throw new SimatError(
        "invalid_credentials",
        401,
        context === "token"
          ? "NIM atau password SIMAT salah."
          : "Sesi SIMAT tidak valid. Silakan coba lagi.",
        diagnostic
      );
    }

    if (response.status === 403) {
      // `gateway` berarti permintaan diblokir sebelum mencapai aturan peran
      // aplikasi. Pesannya dibedakan agar operator tahu ke mana harus bertanya,
      // tanpa membocorkan detail internal ke pengguna.
      const blockedByGateway = info.origin !== "api";

      throw new SimatError(
        "forbidden",
        403,
        context === "profile"
          ? blockedByGateway
            ? "Akses ke profil SIMAT diblokir oleh server SIMAT. Hubungi pengelola SIMAT."
            : "Akses ke profil SIMAT ditolak. Hubungi pengelola SIMAT."
          : blockedByGateway
            ? "Akses ke layanan SIMAT diblokir oleh server SIMAT. Hubungi pengelola SIMAT."
            : "Akses ke layanan SIMAT ditolak. Hubungi pengelola SIMAT.",
        diagnostic
      );
    }

    // API SIMAT dapat membalas 400/422 saat NIM tidak ditemukan atau
    // kredensial ditolak. Petakan ke pesan kredensial generik agar detail
    // akun tidak bocor dan pengguna tidak menerima error 502 yang menyesatkan.
    if (
      context === "token" &&
      (response.status === 400 || response.status === 422)
    ) {
      throw new SimatError(
        "invalid_credentials",
        401,
        "NIM atau password SIMAT salah.",
        diagnostic
      );
    }

    if (response.status >= 500) {
      throw new SimatError(
        "unavailable",
        503,
        "Layanan SIMAT sedang tidak tersedia. Coba lagi nanti.",
        diagnostic
      );
    }

    throw new SimatError(
      "malformed",
      502,
      "Respons layanan SIMAT tidak dapat diproses.",
      diagnostic
    );
  }

  /**
   * Membaca body respons gagal lalu mengklasifikasi sumbernya TANPA mencatat
   * isi body:
   * - `api`     : body JSON (biasanya JSON:API `errors`) dari aplikasi SIMAT.
   * - `gateway` : HTML/teks non-JSON, khas Apache/WAF/IP allowlist.
   * - `empty`   : tidak ada body.
   */
  private async classifyErrorResponse(
    response: Response
  ): Promise<ErrorResponseInfo> {
    const contentType =
      response.headers
        .get("content-type")
        ?.split(";")[0]
        ?.trim()
        .toLowerCase() ?? "";

    let text = "";

    try {
      ({ text } = await readBodyTextWithLimit(
        response,
        MAX_ERROR_BODY_BYTES
      ));
    } catch {
      return { origin: "empty", apiStatus: null, apiTitle: null, contentType };
    }

    if (!text.trim()) {
      return { origin: "empty", apiStatus: null, apiTitle: null, contentType };
    }

    try {
      const payload = JSON.parse(text) as unknown;
      const apiError = firstApiError(payload);

      return {
        origin: "api",
        apiStatus: sanitizeLabel(apiError?.status),
        apiTitle: sanitizeLabel(apiError?.title),
        contentType,
      };
    } catch {
      return {
        origin: "gateway",
        apiStatus: null,
        apiTitle: null,
        contentType,
      };
    }
  }

  private async discardBody(response: Response): Promise<void> {
    try {
      await response.body?.cancel();
    } catch {
      // Diabaikan: body memang tidak dipakai.
    }
  }

  private async readJson(response: Response): Promise<unknown> {
    let result: { text: string; exceeded: boolean };

    try {
      result = await readBodyTextWithLimit(response, MAX_RESPONSE_BYTES);
    } catch {
      throw new SimatError(
        "unavailable",
        503,
        "Layanan SIMAT tidak merespons tepat waktu."
      );
    }

    if (result.exceeded) {
      throw new SimatError(
        "malformed",
        502,
        "Respons layanan SIMAT terlalu besar."
      );
    }

    const text = result.text;

    if (!text) return null;

    try {
      return JSON.parse(text) as unknown;
    } catch {
      throw new SimatError(
        "malformed",
        502,
        "Respons layanan SIMAT tidak valid."
      );
    }
  }
}
