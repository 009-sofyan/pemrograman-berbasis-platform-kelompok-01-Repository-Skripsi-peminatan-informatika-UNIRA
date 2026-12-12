/**
 * Identitas SIMAT yang disimpan sebagai klaim JWT sesi.
 *
 * Klaim ini hanya berisi data yang memang ditampilkan pada profil dan telah
 * diverifikasi saat login. Token/password SIMAT tidak pernah masuk ke klaim
 * maupun database.
 *
 * Catatan: klaim ini hanya untuk tampilan. Otorisasi tetap memakai role dan
 * status akun yang dibaca ulang dari database pada setiap request.
 */
export interface SimatIdentityClaims {
  nim: string;
  nama: string;
  email: string;
  programStudi: string;
  statusAkademik: string;
  thumbnail?: string;
}

const NIM_PATTERN = /^\d{5,20}$/;

function readClaimString(
  source: Record<string, unknown>,
  key: string,
  maxLength: number
): string | null {
  const value = source[key];

  if (typeof value !== "string") return null;

  const trimmed = value.trim();

  if (!trimmed || trimmed.length > maxLength) return null;

  return trimmed;
}

/**
 * Memvalidasi klaim SIMAT dari JWT. Token ditandatangani server, tetapi
 * validasi tetap dilakukan agar token lama/rusak tidak menghasilkan profil
 * yang aneh atau melebihi batas kolom database.
 */
export function parseSimatIdentityClaims(
  value: unknown
): SimatIdentityClaims | null {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    return null;
  }

  const source = value as Record<string, unknown>;
  const nim = readClaimString(source, "nim", 20);
  const nama = readClaimString(source, "nama", 100);
  const email = readClaimString(source, "email", 100);
  const programStudi = readClaimString(source, "programStudi", 100);
  const statusAkademik = readClaimString(source, "statusAkademik", 50);
  const thumbnail = readClaimString(source, "thumbnail", 500);

  if (!nim || !NIM_PATTERN.test(nim)) return null;
  if (!nama || !email || !programStudi || !statusAkademik) return null;

  return thumbnail
    ? { nim, nama, email, programStudi, statusAkademik, thumbnail }
    : { nim, nama, email, programStudi, statusAkademik };
}
