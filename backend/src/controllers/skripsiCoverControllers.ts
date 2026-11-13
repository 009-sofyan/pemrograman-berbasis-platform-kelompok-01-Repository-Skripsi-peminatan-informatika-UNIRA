import type { Response } from "express";
import { eq } from "drizzle-orm";
import { db } from "../db/index.js";
import { skripsi } from "../db/skripsi.js";
import type { AuthRequest } from "../middlewares/authMiddleware.js";
import type { SkripsiCoverContext } from "../middlewares/precheckSkripsiCover.js";
import { hasValidImageMagicBytes } from "../utils/imageValidation.js";
import {
    deleteStoredCoverFile,
    deleteUploadedTempFile,
    toPublicCoverUrl,
    toStoredCoverUrl,
} from "../utils/uploads.js";

export async function uploadCoverSkripsi(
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

        const coverContext = res.locals
            .skripsiCover as SkripsiCoverContext | undefined;

        if (!coverContext) {
            return res.status(500).json({
                message: "Konteks sampul skripsi tidak tersedia",
            });
        }

        if (!req.file) {
            return res.status(400).json({
                message: "Sampul wajib diunggah",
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
                    "File sampul bukan gambar JPG, PNG, atau WEBP yang valid",
            });
        }

        const storedCoverUrl = toStoredCoverUrl(req.file.filename);

        const [result] = await db
            .update(skripsi)
            .set({ coverUrl: storedCoverUrl })
            .where(eq(skripsi.id, coverContext.id));

        if (result.affectedRows === 0) {
            await deleteUploadedTempFile(req.file.path);

            return res.status(404).json({
                message: "Skripsi tidak ditemukan",
            });
        }

        databaseUpdated = true;

        // Cover lama baru dihapus setelah database berhasil menunjuk ke cover
        // baru. Jika update gagal, cover lama tetap dipertahankan.
        await deleteStoredCoverFile(coverContext.coverUrl);

        return res.status(200).json({
            message: "Sampul skripsi berhasil diunggah",
            coverUrl: toPublicCoverUrl(storedCoverUrl),
        });
    } catch (error) {
        if (!databaseUpdated && req.file) {
            await deleteUploadedTempFile(req.file.path);
        }

        console.error("Gagal mengunggah sampul skripsi:", error);

        return res.status(500).json({
            message: "Terjadi kesalahan pada server",
        });
    }
}

export async function deleteCoverSkripsi(
    req: AuthRequest,
    res: Response
) {
    try {
        if (!req.user) {
            return res.status(401).json({
                message: "Autentikasi diperlukan",
            });
        }

        const coverContext = res.locals
            .skripsiCover as SkripsiCoverContext | undefined;

        if (!coverContext) {
            return res.status(500).json({
                message: "Konteks cover skripsi tidak tersedia",
            });
        }

        if (!coverContext.coverUrl) {
            return res.status(404).json({
                message: "Cover skripsi tidak ditemukan",
            });
        }

        const [result] = await db
            .update(skripsi)
            .set({ coverUrl: null })
            .where(eq(skripsi.id, coverContext.id));

        if (result.affectedRows === 0) {
            return res.status(404).json({
                message: "Skripsi tidak ditemukan",
            });
        }

        await deleteStoredCoverFile(coverContext.coverUrl);

        return res.status(200).json({
            message: "Cover skripsi berhasil dihapus",
            coverUrl: null,
        });
    } catch (error) {
        console.error("Gagal menghapus cover skripsi:", error);

        return res.status(500).json({
            message: "Terjadi kesalahan pada server",
        });
    }
}
