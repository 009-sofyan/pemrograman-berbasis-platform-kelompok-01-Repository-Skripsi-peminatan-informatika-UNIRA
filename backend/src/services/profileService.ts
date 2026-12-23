import { eq } from "drizzle-orm";

import { getSimatConfig, type SimatConfig } from "../config/simat.js";
import { db } from "../db/index.js";
import { mahasiswa } from "../db/mahasiswa.js";
import { users } from "../db/users.js";
import { getAngkatan } from "../utils/angkatan.js";
import { toPublicAvatarUrl } from "../utils/uploads.js";
import type { SimatIdentityClaims } from "./simat/identity.js";
import { signSimatPhotoTicket } from "./simat/photoTicket.js";
import type { SimatProfile } from "./simat/types.js";

export type ProfileRole = "mahasiswa" | "kaprodi" | "tendik";
export type AuthProvider = "local" | "simat";
export type AvatarSource = "local" | "simat";

export interface UserProfileRow {
  id: number;
  nama: string;
  email: string;
  role: ProfileRole;
  createdAt: Date | null;
  avatarUrl: string | null;
  nim: string | null;
  programStudi: string | null;
  peminatan: string | null;
}

export interface UserProfile {
  id: number;
  nama: string;
  email: string;
  /** Email akun Repository yang dipakai untuk login lokal. */
  accountEmail: string;
  role: ProfileRole;
  createdAt: Date | null;
  nim: string | null;
  programStudi: string | null;
  angkatan: string | null;
  statusAkademik: string | null;
  peminatan: string | null;
  avatarUrl: string | null;
  avatarSource: AvatarSource | null;
  simatPhotoUrl: string | null;
  authProvider: AuthProvider;
  simatVerified: boolean;
  /**
   * True bila identitas akademik berasal dari SIMAT dan tidak boleh diubah
   * lewat halaman profil. Frontend dapat memakai flag ini untuk mengunci field.
   */
  identityLocked: boolean;
}

/**
 * Mengambil data akun beserta data mahasiswa (bila ada). Relasi dijaga di
 * database, sehingga Kaprodi/Tendik otomatis tidak memiliki data mahasiswa.
 */
export async function getUserProfileRow(
  userId: number
): Promise<UserProfileRow | null> {
  const [row] = await db
    .select({
      id: users.id,
      nama: users.nama,
      email: users.email,
      role: users.role,
      createdAt: users.createdAt,
      avatarUrl: users.avatarUrl,
      nim: mahasiswa.nim,
      programStudi: mahasiswa.programStudi,
      peminatan: mahasiswa.peminatan,
    })
    .from(users)
    .leftJoin(mahasiswa, eq(mahasiswa.userId, users.id))
    .where(eq(users.id, userId))
    .limit(1);

  return row ?? null;
}

/**
 * Membersihkan path foto relatif SIMAT. URL absolut, host lain, path naik
 * (`..`), backslash, dan nilai yang terlalu panjang ditolak.
 */
export function sanitizeSimatThumbnail(
  thumbnail: string | null | undefined
): string | null {
  if (!thumbnail) return null;

  const rawPath = thumbnail.trim().replace(/\\/g, "/");

  if (
    !rawPath ||
    rawPath.length > 500 ||
    rawPath.includes("..") ||
    /^[a-z][a-z0-9+.-]*:\/\//i.test(rawPath) ||
    rawPath.startsWith("//")
  ) {
    return null;
  }

  return rawPath;
}

/**
 * Path foto yang boleh disimpan sebagai snapshot identitas SIMAT. Foto hanya
 * disimpan bila fitur foto aktif dan basis URL foto sudah dikonfigurasi.
 */
export function resolveSimatSnapshotThumbnail(
  thumbnail: string | null | undefined,
  config: SimatConfig
): string | null {
  if (!config.photoEnabled) return null;
  if (!config.photoBaseUrl && !config.baseUrl) return null;

  return sanitizeSimatThumbnail(thumbnail);
}

/**
 * Membentuk klaim identitas SIMAT dari profil yang sudah divalidasi.
 *
 * Path foto hanya dimasukkan bila pemakaian foto SIMAT sudah diizinkan lewat
 * konfigurasi. Dengan demikian token tidak membawa data foto saat kebijakan
 * akses belum disetujui.
 */
export function buildSimatIdentityClaims(
  profile: SimatProfile,
  config: SimatConfig
): SimatIdentityClaims {
  const thumbnail = resolveSimatSnapshotThumbnail(profile.thumbnail, config);

  const claims: SimatIdentityClaims = {
    nim: profile.nim.trim(),
    nama: profile.nama.trim(),
    email: profile.email.trim().toLowerCase(),
    programStudi: config.prodiNama,
    statusAkademik: profile.status.trim(),
  };

  return thumbnail ? { ...claims, thumbnail } : claims;
}

/**
 * Mengubah path foto relatif SIMAT menjadi URL proxy internal.
 *
 * Hanya diaktifkan bila `SIMAT_PHOTO_ENABLED=true` dan basis URL foto sudah
 * ditetapkan (SIMAT_PHOTO_BASE_URL atau SIMAT_BASE_URL). URL absolut dari
 * SIMAT ditolak agar frontend tidak pernah memuat gambar dari host yang tidak
 * disetujui. URL yang dikembalikan memakai tiket bertanda tangan berumur satu
 * jam dan tidak membocorkan host foto SIMAT.
 */
export function resolveSimatPhotoUrl(
  userId: number,
  thumbnail: string | null | undefined
): string | null {
  const config = getSimatConfig();
  const rawBase = config.photoBaseUrl || config.baseUrl;

  if (!config.photoEnabled || !rawBase) {
    return null;
  }

  const rawPath = sanitizeSimatThumbnail(thumbnail);

  if (!rawPath) {
    return null;
  }

  let base: URL;

  try {
    base = new URL(rawBase);
  } catch {
    return null;
  }

  const secure =
    base.protocol === "https:" ||
    (base.protocol === "http:" && config.allowInsecureHttp);

  if (!secure) return null;

  const cleanPath = rawPath.replace(/^\/+/, "");

  if (!cleanPath) return null;

  const encodedPath = cleanPath
    .split("/")
    .filter((segment) => segment.length > 0)
    .map((segment) => encodeURIComponent(segment))
    .join("/");

  if (!encodedPath) return null;

  try {
    const resolved = new URL(
      `${rawBase.replace(/\/+$/, "")}/${encodedPath}`
    );

    if (
      resolved.protocol !== base.protocol ||
      resolved.host !== base.host
    ) {
      return null;
    }

    const ticket = signSimatPhotoTicket(userId, rawPath);

    return `/api/auth/simat/photo?t=${encodeURIComponent(ticket)}`;
  } catch {
    return null;
  }
}

/**
 * Menggabungkan data database dengan identitas SIMAT (bila sesi login memakai
 * SIMAT). Peminatan dan foto manual selalu diambil dari database Repository.
 */
export function composeUserProfile(
  row: UserProfileRow,
  simat: SimatIdentityClaims | null
): UserProfile {
  const isMahasiswa = row.role === "mahasiswa";
  const nim = isMahasiswa ? simat?.nim ?? row.nim ?? null : null;
  const programStudi = isMahasiswa
    ? simat?.programStudi ?? row.programStudi ?? null
    : null;
  const statusAkademik = isMahasiswa ? simat?.statusAkademik ?? null : null;
  const peminatan = isMahasiswa ? row.peminatan ?? null : null;
  const localAvatar = toPublicAvatarUrl(row.avatarUrl);
  const simatPhotoUrl = isMahasiswa
    ? resolveSimatPhotoUrl(row.id, simat?.thumbnail)
    : null;
  const avatarUrl = localAvatar ?? simatPhotoUrl;
  const avatarSource: AvatarSource | null = localAvatar
    ? "local"
    : simatPhotoUrl
      ? "simat"
      : null;

  return {
    id: row.id,
    nama: simat?.nama ?? row.nama,
    email: simat?.email ?? row.email,
    accountEmail: row.email,
    role: row.role,
    createdAt: row.createdAt,
    nim,
    programStudi,
    angkatan: getAngkatan(nim),
    statusAkademik,
    peminatan,
    avatarUrl,
    avatarSource,
    simatPhotoUrl,
    authProvider: simat ? "simat" : "local",
    simatVerified: Boolean(simat),
    identityLocked: Boolean(simat),
  };
}
