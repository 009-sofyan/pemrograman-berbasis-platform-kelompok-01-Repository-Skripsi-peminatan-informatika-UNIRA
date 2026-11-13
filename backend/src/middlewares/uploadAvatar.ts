import crypto from "node:crypto";
import type { RequestHandler } from "express";
import multer from "multer";
import {
    AVATAR_UPLOAD_DIR,
    deleteUploadedTempFile,
} from "../utils/uploads.js";
import {
    imageExtensionForMimeType,
    isAllowedImageMimeType,
} from "../utils/imageValidation.js";

const AVATAR_MAX_SIZE = 2 * 1024 * 1024;

class AvatarUploadValidationError extends Error {
    constructor(message: string) {
        super(message);
        this.name = "AvatarUploadValidationError";
    }
}

const storage = multer.diskStorage({
    destination: (_req, _file, cb) => {
        cb(null, AVATAR_UPLOAD_DIR);
    },
    filename: (_req, file, cb) => {
        const extension = isAllowedImageMimeType(file.mimetype)
            ? imageExtensionForMimeType(file.mimetype)
            : ".jpg";
        cb(null, `${crypto.randomUUID()}${extension}`);
    },
});

const fileFilter: multer.Options["fileFilter"] = (
    _req,
    file,
    cb
) => {
    if (!isAllowedImageMimeType(file.mimetype)) {
        return cb(
            new AvatarUploadValidationError(
                "Format foto harus JPG, PNG, atau WEBP"
            )
        );
    }

    cb(null, true);
};

const uploadSingleAvatar = multer({
    storage,
    fileFilter,
    limits: {
        fileSize: AVATAR_MAX_SIZE,
        files: 1,
    },
}).single("avatar");

export const uploadUserAvatar: RequestHandler = (req, res, next) => {
    uploadSingleAvatar(req, res, (error: unknown) => {
        if (!error) {
            next();
            return;
        }

        void deleteUploadedTempFile(req.file?.path);

        if (error instanceof multer.MulterError) {
            if (error.code === "LIMIT_FILE_SIZE") {
                return res.status(413).json({
                    message:
                        "Ukuran foto melebihi batas maksimal 2 MB",
                });
            }

            if (
                error.code === "LIMIT_FILE_COUNT" ||
                error.code === "LIMIT_UNEXPECTED_FILE"
            ) {
                return res.status(400).json({
                    message:
                        "Hanya satu foto yang dapat diunggah pada field 'avatar'",
                });
            }

            return res.status(400).json({
                message: "Foto yang diunggah tidak valid",
            });
        }

        if (error instanceof AvatarUploadValidationError) {
            return res.status(415).json({
                message: error.message,
            });
        }

        console.error("Gagal memproses upload foto profil:", error);

        return res.status(400).json({
            message: "Foto tidak dapat diproses",
        });
    });
};
