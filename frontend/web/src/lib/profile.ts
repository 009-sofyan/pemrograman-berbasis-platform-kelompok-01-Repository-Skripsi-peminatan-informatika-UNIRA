import type { User } from "../types";

const PROFILE_PREFIX = "repository-skripsi.profile";

export interface ProfilePatch {
  nama?: string;
  telepon?: string;
  bio?: string;
}

function storageKey(userId: number): string {
  return `${PROFILE_PREFIX}.${userId}`;
}

function sanitizeProfile(value: unknown): ProfilePatch | null {
  if (!value || typeof value !== "object") return null;
  const record = value as Record<string, unknown>;
  const profile: ProfilePatch = {};

  if (typeof record.nama === "string") profile.nama = record.nama;
  if (typeof record.telepon === "string") profile.telepon = record.telepon;
  if (typeof record.bio === "string") profile.bio = record.bio;

  return Object.keys(profile).length > 0 ? profile : null;
}

export function getLocalProfile(userId: number): ProfilePatch | null {
  try {
    const raw = localStorage.getItem(storageKey(userId));
    if (!raw) return null;
    return sanitizeProfile(JSON.parse(raw) as unknown);
  } catch {
    return null;
  }
}

export function saveLocalProfile(userId: number, patch: ProfilePatch): ProfilePatch {
  const current = getLocalProfile(userId) ?? {};
  const next: ProfilePatch = { ...current };

  if (typeof patch.nama === "string") next.nama = patch.nama;
  if (typeof patch.telepon === "string") next.telepon = patch.telepon;
  if (typeof patch.bio === "string") next.bio = patch.bio;

  try {
    localStorage.setItem(storageKey(userId), JSON.stringify(next));
  } catch {
    /* storage may be full or unavailable; keep the in-memory update */
  }

  return next;
}

/**
 * Profil teks tetap disimpan lokal, tetapi avatar lama (data URL/base64) tidak
 * boleh lagi menimpa avatar server. Fungsi ini membersihkan sisa kunci avatar
 * dari penyimpanan versi sebelumnya.
 */
export function clearLegacyAvatar(userId: number): void {
  try {
    const key = storageKey(userId);
    const raw = localStorage.getItem(key);
    if (!raw) return;

    const parsed = JSON.parse(raw) as unknown;
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return;

    const record = parsed as Record<string, unknown>;
    if (!Object.prototype.hasOwnProperty.call(record, "avatarUrl")) return;

    delete record.avatarUrl;

    if (Object.keys(record).length === 0) {
      localStorage.removeItem(key);
    } else {
      localStorage.setItem(key, JSON.stringify(record));
    }
  } catch {
    /* ignore corrupted or unavailable storage */
  }
}

/**
 * Identitas SIMAT yang sudah terverifikasi tidak boleh ditimpa overlay lokal
 * (mis. nama lama yang pernah diedit di perangkat ini). Data lokal lain seperti
 * telepon dan bio tetap boleh ditampilkan.
 */
export function applyLocalProfile(user: User): User {
  const profile = getLocalProfile(user.id);
  if (!profile) return user;

  if (user.simatVerified || user.identityLocked) {
    const { nama: _ignored, ...localExtras } = profile;
    return Object.keys(localExtras).length > 0
      ? { ...user, ...localExtras }
      : user;
  }

  return { ...user, ...profile };
}
