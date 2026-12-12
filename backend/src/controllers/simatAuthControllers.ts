import type { NextFunction, Request, Response } from "express";
import { eq } from "drizzle-orm";

import { getSimatConfig, isSimatLoginReady } from "../config/simat.js";
import { db } from "../db/index.js";
import { users } from "../db/users.js";
import { loginWithSimat } from "../services/simatAuthService.js";
import { fetchSimatPhoto } from "../services/simat/photoProxy.js";
import { verifySimatPhotoTicket } from "../services/simat/photoTicket.js";
import { SimatError } from "../services/simat/types.js";
import type { SimatLoginInput } from "../validation/schemas.js";

/**
 * Menandai kesiapan login SIMAT untuk frontend. Tidak membocorkan alamat,
 * kode program studi, atau konfigurasi sensitif lain.
 */
export function simatConfig(_req: Request, res: Response): void {
  const config = getSimatConfig();

  res.status(200).json({
    enabled: isSimatLoginReady(),
    mode: config.mode,
    prodiConfigured: config.prodiInformatika.length > 0,
  });
}

export async function simatLogin(
  req: Request,
  res: Response,
  next: NextFunction
): Promise<void> {
  try {
    const { nim, password } = req.body as SimatLoginInput;
    const result = await loginWithSimat(nim, password);

    if (result.type === "active") {
      res.status(200).json({
        message: "Login SIMAT berhasil",
        token: result.token,
        user: result.user,
      });
      return;
    }

    if (result.type === "pending") {
      res.status(202).json({
        message: result.message,
        pending: true,
      });
      return;
    }

    if (result.type === "unverified") {
      // Kredensial SIMAT diterima (token diperoleh), tetapi identitas mahasiswa
      // belum dapat diverifikasi. Tidak ada sesi/token Repository pada respons.
      res.status(424).json({
        message: result.message,
        verified: false,
      });
      return;
    }

    res.status(403).json({ message: result.message });
  } catch (error) {
    if (error instanceof SimatError) {
      res.status(error.statusCode).json({ message: error.publicMessage });
      return;
    }

    next(error);
  }
}

/**
 * Proxy foto SIMAT untuk pengguna yang sedang login.
 *
 * Tag <img> tidak dapat mengirim header Authorization, sehingga akses memakai
 * tiket bertanda tangan berumur pendek dari `GET /auth/me`. Tiket terikat pada
 * ID pengguna, dan pengguna harus masih berstatus ACTIVE. Semua kegagalan
 * (tiket tidak sah, foto nonaktif, host tidak sah, tipe/ukuran salah) dibalas
 * 404 agar tidak membocorkan detail.
 */
export async function simatPhoto(
  req: Request,
  res: Response
): Promise<void> {
  const ticket =
    typeof req.query.t === "string" ? req.query.t : "";
  const payload = verifySimatPhotoTicket(ticket);

  if (!payload) {
    res.status(404).json({ message: "Foto tidak ditemukan" });
    return;
  }

  try {
    const [owner] = await db
      .select({ id: users.id, status: users.status })
      .from(users)
      .where(eq(users.id, payload.uid))
      .limit(1);

    if (!owner || owner.status !== "ACTIVE") {
      res.status(404).json({ message: "Foto tidak ditemukan" });
      return;
    }

    const photo = await fetchSimatPhoto(payload.thumb);

    if (!photo) {
      res.status(404).json({ message: "Foto tidak ditemukan" });
      return;
    }

    res.setHeader("Content-Type", photo.contentType);
    res.setHeader("Content-Length", String(photo.body.length));
    res.setHeader("Cache-Control", "private, max-age=3600");
    res.setHeader("X-Content-Type-Options", "nosniff");
    res.status(200).send(photo.body);
  } catch {
    res.status(404).json({ message: "Foto tidak ditemukan" });
  }
}
