/**
 * Satu-satunya sumber nilai status skripsi untuk backend. Nilai ini harus
 * sama dengan enum kolom `skripsi.status` di database dan konstanta yang
 * dipakai frontend.
 */
export const SKRIPSI_STATUS_VALUES = [
    "draft",
    "diajukan",
    "disetujui",
    "ditolak",
] as const;

export type SkripsiStatus = (typeof SKRIPSI_STATUS_VALUES)[number];

const STATUS_PRIORITY: Record<SkripsiStatus, number> = {
    disetujui: 0,
    diajukan: 1,
    ditolak: 2,
    draft: 3,
};

export function isSkripsiStatus(value: unknown): value is SkripsiStatus {
    return (
        typeof value === "string" &&
        (SKRIPSI_STATUS_VALUES as readonly string[]).includes(value)
    );
}

/**
 * Semakin kecil nilainya, semakin diprioritaskan saat satu mahasiswa
 * memiliki lebih dari satu baris skripsi lama. Status yang tidak dikenal
 * diletakkan paling akhir agar tidak pernah mengalahkan data yang valid.
 */
export function skripsiStatusPriority(value: unknown): number {
    return isSkripsiStatus(value)
        ? STATUS_PRIORITY[value]
        : SKRIPSI_STATUS_VALUES.length;
}
