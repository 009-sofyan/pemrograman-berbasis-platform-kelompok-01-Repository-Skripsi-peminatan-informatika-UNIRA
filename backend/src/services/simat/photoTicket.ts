import jwt from "jsonwebtoken";

import { getJwtSecret } from "../../config/env.js";

/**
 * Tiket berumur pendek untuk mengakses proxy foto SIMAT.
 *
 * Tag <img> tidak dapat mengirim header Authorization, sehingga proxy foto
 * memakai tiket bertanda tangan sebagai kredensial. Tiket hanya berlaku untuk
 * satu pengguna dan satu path foto, tidak memuat token SIMAT, dan kedaluwarsa
 * dalam satu jam (sama dengan batas cache internal foto).
 */
const AUDIENCE = "simat-photo";
const TICKET_TTL = "1h";

export interface SimatPhotoTicket {
  /** ID pengguna Repository pemilik tiket. */
  uid: number;
  /** Path foto SIMAT yang sudah divalidasi saat tiket dibuat. */
  thumb: string;
}

export function signSimatPhotoTicket(
  userId: number,
  thumbnail: string
): string {
  return jwt.sign({ uid: userId, thumb: thumbnail }, getJwtSecret(), {
    algorithm: "HS256",
    audience: AUDIENCE,
    expiresIn: TICKET_TTL,
  });
}

export function verifySimatPhotoTicket(
  token: string
): SimatPhotoTicket | null {
  if (!token || token.length > 4096) return null;

  try {
    const payload = jwt.verify(token, getJwtSecret(), {
      algorithms: ["HS256"],
      audience: AUDIENCE,
    });

    if (
      typeof payload !== "object" ||
      payload === null ||
      Array.isArray(payload)
    ) {
      return null;
    }

    const source = payload as Record<string, unknown>;
    const uid = source.uid;
    const thumb = source.thumb;

    if (
      typeof uid !== "number" ||
      !Number.isInteger(uid) ||
      uid <= 0
    ) {
      return null;
    }

    if (typeof thumb !== "string") return null;

    const trimmed = thumb.trim();

    if (!trimmed || trimmed.length > 500) return null;

    return { uid, thumb: trimmed };
  } catch {
    return null;
  }
}
