/**
 * Satu-satunya sumber nilai status skripsi untuk frontend. Nilai ini harus
 * sama dengan enum `skripsi.status` di database dan konstanta backend.
 */
export const SKRIPSI_STATUS_VALUES = [
  "draft",
  "diajukan",
  "disetujui",
  "ditolak",
] as const;

export type SkripsiStatus = (typeof SKRIPSI_STATUS_VALUES)[number];

export function isSkripsiStatus(value: unknown): value is SkripsiStatus {
  return (
    typeof value === "string" &&
    (SKRIPSI_STATUS_VALUES as readonly string[]).includes(value)
  );
}
