import type { Skripsi } from "../types";
import { mediaUrl } from "./media";

/**
 * Bentuk minimal data skripsi yang dibutuhkan untuk menentukan sumber cover.
 * `cover_url` ikut dibaca sebagai toleransi bila API mengirim snake_case.
 */
export type CoverSkripsi = Pick<Skripsi, "id"> & {
  coverUrl?: string | null;
  cover_url?: string | null;
  updatedAt?: string | null;
};

/**
 * Satu-satunya sumber URL sampul. Sampul permanen berasal dari API; bila
 * kosong, pemanggil menampilkan GeneratedCover.
 */
export function resolveCover(skripsi: CoverSkripsi): string | null {
  return mediaUrl(
    skripsi.coverUrl ?? skripsi.cover_url,
    skripsi.updatedAt ?? null,
  );
}
