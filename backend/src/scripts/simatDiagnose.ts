import { getSimatConfig } from "../config/simat.js";

/**
 * Diagnosa manual endpoint profil SIMAT (`GET /v1/saya`).
 *
 * Alat ini hanya untuk operator/developer. Alat ini TIDAK pernah mencetak
 * access token, password, atau nilai data pribadi. Token dibaca dari
 * environment `SIMAT_PROBE_TOKEN` agar tidak tersimpan sebagai argumen proses
 * atau riwayat perintah.
 *
 * Pemakaian (PowerShell, dari folder `backend`):
 *   $env:SIMAT_PROBE_TOKEN = "<access token dari Postman>"
 *   npm run simat:diagnose
 *   Remove-Item Env:SIMAT_PROBE_TOKEN
 *
 * Tujuan utama: membedakan
 * - 403 dari aplikasi SIMAT (body JSON:API) → masalah scope/role/izin client;
 * - 403 dari gateway/WAF (body HTML/non-JSON) → masalah IP allowlist/WAF;
 * - 401 → token tidak valid/kedaluwarsa (±5 menit).
 */

const MAX_BODY_BYTES = 32 * 1024;

function truncate(value: string, max: number): string {
  return value.length > max ? `${value.slice(0, max)}...<dipotong>` : value;
}

function printField(label: string, value: string | null | undefined): void {
  if (value === null || value === undefined || value === "") return;
  console.log(`${label.padEnd(22)}: ${value}`);
}

async function main(): Promise<void> {
  const token = (process.env.SIMAT_PROBE_TOKEN ?? "").trim();

  if (!token) {
    console.error(
      "SIMAT_PROBE_TOKEN belum diisi.\n" +
        'Set environment variable berisi access token SIMAT, misalnya di PowerShell:\n' +
        '  $env:SIMAT_PROBE_TOKEN = "<access token dari Postman>"\n' +
        "  npm run simat:diagnose\n" +
        "Token tidak akan dicetak oleh alat ini."
    );
    process.exitCode = 1;
    return;
  }

  const config = getSimatConfig();
  const baseUrl = (config.baseUrl || "https://simat.example.test").replace(
    /\/+$/,
    ""
  );
  const profileUrl = `${baseUrl}${config.profilePath}`;

  console.log("=== Diagnosa endpoint profil SIMAT ===");
  try {
    console.log(`host                  : ${new URL(baseUrl).host}`);
  } catch {
    console.error("SIMAT_BASE_URL tidak valid. Periksa konfigurasi.");
    process.exitCode = 1;
    return;
  }
  console.log(`path                  : ${config.profilePath}`);
  console.log(`mode                  : ${config.mode}`);
  console.log("token                 : diberikan (tidak dicetak)");
  console.log(`timeout               : ${config.timeoutMs} ms`);
  console.log("");

  const started = Date.now();
  let response: Response;

  try {
    response = await fetch(profileUrl, {
      method: "GET",
      headers: {
        Authorization: `Bearer ${token}`,
        Accept: "application/vnd.api+json",
      },
      // Sama seperti klien produksi: redirect tidak diikuti agar token tidak
      // terkirim ke host lain.
      redirect: "manual",
      cache: "no-store",
      referrerPolicy: "no-referrer",
      signal: AbortSignal.timeout(config.timeoutMs),
    });
  } catch (error) {
    console.error("Permintaan gagal sebelum menerima respons HTTP.");
    console.error(
      error instanceof Error
        ? `${error.name}: ${error.message}`
        : "Error tidak dikenal"
    );
    process.exitCode = 2;
    return;
  }

  const elapsed = Date.now() - started;
  const bodyText = Buffer.from(await response.arrayBuffer())
    .subarray(0, MAX_BODY_BYTES)
    .toString("utf8");

  console.log(
    `status                : ${`${response.status} ${response.statusText}`.trim()}`
  );
  console.log(`durasi                : ${elapsed} ms`);
  printField("content-type", response.headers.get("content-type"));
  printField("server", response.headers.get("server"));
  printField("www-authenticate", response.headers.get("www-authenticate"));
  printField("retry-after", response.headers.get("retry-after"));
  printField("x-request-id", response.headers.get("x-request-id"));

  if (response.status >= 300 && response.status < 400) {
    const location = response.headers.get("location");
    let locationPath = "tidak dapat diurai";

    if (location) {
      try {
        locationPath = new URL(location, baseUrl).pathname;
      } catch {
        locationPath = "tidak dapat diurai";
      }
    }

    console.log(`redirect path         : ${locationPath}`);
  }

  console.log("");
  console.log("--- analisis body (nilai data pribadi tidak ditampilkan) ---");

  let parsed: unknown = null;

  try {
    parsed = JSON.parse(bodyText) as unknown;
  } catch {
    parsed = null;
  }

  const isJsonObject =
    typeof parsed === "object" && parsed !== null && !Array.isArray(parsed);

  if (isJsonObject) {
    const root = parsed as Record<string, unknown>;
    const errors = root.errors;

    if (errors) {
      const list = Array.isArray(errors) ? errors : [errors];

      for (const item of list) {
        const record = (item ?? {}) as Record<string, unknown>;
        console.log(`error.status          : ${String(record.status ?? "-")}`);
        console.log(`error.title           : ${String(record.title ?? "-")}`);
        console.log(
          `error.detail          : ${truncate(
            String(record.detail ?? "-"),
            200
          )}`
        );
      }
    } else {
      const data = (root.data ?? {}) as Record<string, unknown>;
      const attributes = (data.attributes ?? {}) as Record<string, unknown>;

      console.log("body                  : JSON tanpa `errors` (kemungkinan berhasil)");
      console.log(`data.id ada?          : ${data.id === undefined ? "tidak" : "ya"}`);

      for (const key of [
        "nama",
        "email",
        "prodi",
        "status",
        "type",
        "thumbnail",
      ]) {
        console.log(
          `attributes.${key.padEnd(9)} : ${
            attributes[key] === undefined ? "tidak" : "ya"
          }`
        );
      }
    }
  } else if (/<(?:!doctype|html|head|body)/i.test(bodyText)) {
    const title = /<title[^>]*>([^<]*)<\/title>/i.exec(bodyText)?.[1]?.trim();

    console.log("body                  : HTML (bukan JSON:API)");
    console.log(`judul halaman         : ${title ?? "tidak ada"}`);
  } else if (bodyText.trim()) {
    console.log("body                  : teks/non-JSON");
    console.log(`cuplikan              : ${truncate(bodyText, 200)}`);
  } else {
    console.log("body                  : kosong");
  }

  console.log("");
  console.log("--- kesimpulan ---");

  if (response.status === 200) {
    console.log(
      "Endpoint profil dapat diakses. Lanjutkan uji login pada database uji terpisah."
    );
  } else if (response.status === 401) {
    console.log(
      "Token tidak dikenali atau kedaluwarsa (access token dilaporkan ±5 menit). Minta token baru, lalu ulangi segera."
    );
  } else if (response.status === 403 && isJsonObject) {
    console.log(
      "403 dari APLIKASI SIMAT (body JSON:API). Token valid, tetapi otorisasi endpoint profil ditolak."
    );
    console.log(
      "Tanyakan ke pengelola: scope/audience token `client=<client-id>`, role/permission akun, dan apakah client ini berhak memanggil endpoint profil."
    );
  } else if (response.status === 403) {
    console.log(
      "403 dari GATEWAY/WAF (body HTML/non-JSON). Permintaan diblokir sebelum mencapai aplikasi."
    );
    console.log(
      "Tanyakan ke pengelola: IP allowlist endpoint profil, aturan WAF/ModSecurity, dan header yang diwajibkan."
    );
  } else if (response.status >= 300 && response.status < 400) {
    console.log(
      "Endpoint mengarahkan (redirect). Sesuaikan SIMAT_PROFILE_PATH; jangan mengikuti redirect sambil membawa token."
    );
  } else {
    console.log(
      `Status ${response.status}. Laporkan status, content-type, server, dan waktu request ke pengelola SIMAT.`
    );
  }
}

void main();
