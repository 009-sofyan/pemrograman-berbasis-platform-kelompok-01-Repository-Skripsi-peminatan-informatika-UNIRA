import { resolveFileUrl } from "./files";

export type MediaVersion = string | number | null | undefined;

/**
 * Membangun URL publik untuk media unggahan (sampul/avatar) dan menambahkan
 * token versi sebagai cache busting. Token biasanya berasal dari `updatedAt`
 * atau nama file UUID, sehingga gambar baru tidak tertahan cache lama.
 */
export function mediaUrl(
  path: string | null | undefined,
  version?: MediaVersion,
): string | null {
  const base = resolveFileUrl(path);
  if (!base) return null;

  if (version === null || version === undefined) return base;

  const token = String(version).trim();
  if (!token) return base;

  // Data URL dan blob URL tidak membutuhkan query tambahan.
  if (/^(?:data:|blob:)/i.test(base)) return base;

  const separator = base.includes("?") ? "&" : "?";
  return `${base}${separator}v=${encodeURIComponent(token)}`;
}
