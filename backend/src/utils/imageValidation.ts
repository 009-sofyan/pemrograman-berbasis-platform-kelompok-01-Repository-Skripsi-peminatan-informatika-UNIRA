import fs from "node:fs";

export const ALLOWED_IMAGE_MIME_TYPES = [
    "image/jpeg",
    "image/png",
    "image/webp",
] as const;

export type AllowedImageMimeType =
    (typeof ALLOWED_IMAGE_MIME_TYPES)[number];

const PNG_SIGNATURE = Buffer.from([
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
]);
const JPEG_SIGNATURE = Buffer.from([0xff, 0xd8, 0xff]);
const WEBP_RIFF_SIGNATURE = Buffer.from("RIFF", "ascii");
const WEBP_FORMAT_SIGNATURE = Buffer.from("WEBP", "ascii");

export function isAllowedImageMimeType(
    mimeType: string
): mimeType is AllowedImageMimeType {
    return (ALLOWED_IMAGE_MIME_TYPES as readonly string[]).includes(
        mimeType
    );
}

export function imageExtensionForMimeType(
    mimeType: AllowedImageMimeType
): ".jpg" | ".png" | ".webp" {
    if (mimeType === "image/png") return ".png";
    if (mimeType === "image/webp") return ".webp";
    return ".jpg";
}

/**
 * Memastikan isi file benar-benar gambar sesuai MIME yang dikirim klien.
 * Ekstensi file saja tidak pernah dipercaya.
 */
export async function hasValidImageMagicBytes(
    filePath: string,
    mimeType: string
): Promise<boolean> {
    if (!isAllowedImageMimeType(mimeType)) return false;

    const handle = await fs.promises.open(filePath, "r");

    try {
        const buffer = Buffer.alloc(12);
        const { bytesRead } = await handle.read(
            buffer,
            0,
            buffer.length,
            0
        );

        if (mimeType === "image/png") {
            return (
                bytesRead >= PNG_SIGNATURE.length &&
                buffer.subarray(0, PNG_SIGNATURE.length).equals(PNG_SIGNATURE)
            );
        }

        if (mimeType === "image/jpeg") {
            return (
                bytesRead >= JPEG_SIGNATURE.length &&
                buffer
                    .subarray(0, JPEG_SIGNATURE.length)
                    .equals(JPEG_SIGNATURE)
            );
        }

        // WEBP: "RIFF" (4 byte) + ukuran (4 byte) + "WEBP" (4 byte).
        return (
            bytesRead >= 12 &&
            buffer.subarray(0, 4).equals(WEBP_RIFF_SIGNATURE) &&
            buffer.subarray(8, 12).equals(WEBP_FORMAT_SIGNATURE)
        );
    } finally {
        await handle.close();
    }
}
