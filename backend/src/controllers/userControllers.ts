import type { Response } from "express";
import { eq } from "drizzle-orm";
import { db } from "../db/index.js";
import { users } from "../db/users.js";
import type { AuthRequest } from "../middlewares/authMiddleware.js";
import { hasValidImageMagicBytes } from "../utils/imageValidation.js";
import {
    deleteStoredAvatarFile,
    deleteUploadedTempFile,
    toPublicAvatarUrl,
    toStoredAvatarUrl,
} from "../utils/uploads.js";

export async function getProfile(
  req: AuthRequest,
  res: Response
) {
  try {
    if (!req.user) {
      return res.status(401).json({
        message: "Autentikasi diperlukan",
      });
    }

    const [user] = await db
      .select({
        id: users.id,
        nama: users.nama,
        email: users.email,
        role: users.role,
        avatarUrl: users.avatarUrl,
        createdAt: users.createdAt,
      })
      .from(users)
      .where(eq(users.id, req.user.id))
      .limit(1);

    if (!user) {
      return res.status(404).json({
        message: "Pengguna tidak ditemukan",
      });
    }

    return res.status(200).json({
      message: "Profil pengguna berhasil diambil",
      user: {
        ...user,
        avatarUrl: toPublicAvatarUrl(user.avatarUrl),
      },
    });
  } catch (error) {
    console.error("Gagal mengambil profil:", error);

    return res.status(500).json({
      message: "Terjadi kesalahan pada server",
    });
  }
}

export async function uploadAvatar(
  req: AuthRequest,
  res: Response
) {
  let databaseUpdated = false;

  try {
    if (!req.user) {
      return res.status(401).json({
        message: "Autentikasi diperlukan",
      });
    }

    if (!req.file) {
      return res.status(400).json({
        message: "Foto wajib diunggah",
      });
    }

    if (
      !(await hasValidImageMagicBytes(
        req.file.path,
        req.file.mimetype
      ))
    ) {
      await deleteUploadedTempFile(req.file.path);

      return res.status(415).json({
        message:
          "File foto bukan gambar JPG, PNG, atau WEBP yang valid",
      });
    }

    const [currentUser] = await db
      .select({
        id: users.id,
        avatarUrl: users.avatarUrl,
      })
      .from(users)
      .where(eq(users.id, req.user.id))
      .limit(1);

    if (!currentUser) {
      await deleteUploadedTempFile(req.file.path);

      return res.status(404).json({
        message: "Pengguna tidak ditemukan",
      });
    }

    const storedAvatarUrl = toStoredAvatarUrl(req.file.filename);

    const [result] = await db
      .update(users)
      .set({ avatarUrl: storedAvatarUrl })
      .where(eq(users.id, req.user.id));

    if (result.affectedRows === 0) {
      await deleteUploadedTempFile(req.file.path);

      return res.status(404).json({
        message: "Pengguna tidak ditemukan",
      });
    }

    databaseUpdated = true;

    // Hapus file lama setelah database menunjuk ke file baru.
    await deleteStoredAvatarFile(currentUser.avatarUrl);

    return res.status(200).json({
      message: "Foto profil berhasil diunggah",
      avatarUrl: toPublicAvatarUrl(storedAvatarUrl),
    });
  } catch (error) {
    if (!databaseUpdated && req.file) {
      await deleteUploadedTempFile(req.file.path);
    }

    console.error("Gagal mengunggah foto profil:", error);

    return res.status(500).json({
      message: "Terjadi kesalahan pada server",
    });
  }
}

export async function deleteAvatar(
  req: AuthRequest,
  res: Response
) {
  try {
    if (!req.user) {
      return res.status(401).json({
        message: "Autentikasi diperlukan",
      });
    }

    const [currentUser] = await db
      .select({
        id: users.id,
        avatarUrl: users.avatarUrl,
      })
      .from(users)
      .where(eq(users.id, req.user.id))
      .limit(1);

    if (!currentUser) {
      return res.status(404).json({
        message: "Pengguna tidak ditemukan",
      });
    }

    if (!currentUser.avatarUrl) {
      return res.status(404).json({
        message: "Foto profil tidak ditemukan",
      });
    }

    await db
      .update(users)
      .set({ avatarUrl: null })
      .where(eq(users.id, req.user.id));

    await deleteStoredAvatarFile(currentUser.avatarUrl);

    return res.status(200).json({
      message: "Foto profil berhasil dihapus",
      avatarUrl: null,
    });
  } catch (error) {
    console.error("Gagal menghapus foto profil:", error);

    return res.status(500).json({
      message: "Terjadi kesalahan pada server",
    });
  }
}
