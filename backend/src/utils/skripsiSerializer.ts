import {
    toPublicCoverUrl,
    toSkripsiDownloadUrl,
} from "./uploads.js";

interface SkripsiResponseRow {
    id: number;
    fileUrl: string | null;
    coverUrl: string | null;
}

type SerializedSkripsi<T extends SkripsiResponseRow> = Omit<
    T,
    "fileUrl" | "coverUrl"
> & {
    fileUrl: string | null;
    coverUrl: string | null;
};

/**
 * Serializer tunggal untuk semua respons skripsi. Path file internal tidak
 * pernah dikirim ke klien; PDF hanya menjadi URL unduhan terautentikasi dan
 * cover hanya menjadi URL statis yang aman.
 */
export function serializeSkripsi<T extends SkripsiResponseRow>(
    row: T,
    options: { includeDownloadUrl: boolean }
): SerializedSkripsi<T> {
    const { fileUrl, coverUrl, ...rest } = row;

    return {
        ...rest,
        fileUrl:
            options.includeDownloadUrl && fileUrl
                ? toSkripsiDownloadUrl(row.id)
                : null,
        coverUrl: toPublicCoverUrl(coverUrl),
    };
}

export function serializeCoverUrl(
    coverUrl: string | null | undefined
): string | null {
    return toPublicCoverUrl(coverUrl);
}
