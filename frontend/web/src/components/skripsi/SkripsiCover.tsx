import { useEffect, useMemo, useState } from "react";
import type { PeminatanValue } from "../../types";
import { cn } from "../../lib/cn";
import { resolveCover, type CoverSkripsi } from "../../lib/cover";
import { GeneratedCover } from "./GeneratedCover";

/**
 * Sampul skripsi memakai cover permanen dari API. Bila cover kosong atau
 * gagal dimuat, GeneratedCover ditampilkan agar tidak pernah ada gambar rusak.
 * Area gambar selalu 3:4 supaya tidak menimbulkan layout shift.
 */
export function SkripsiCover({
  id,
  judul,
  peminatan,
  tahun,
  author,
  coverUrl,
  skripsi,
  className,
  priority = false,
}: {
  id: number;
  judul: string;
  peminatan: PeminatanValue;
  tahun: number | string;
  author?: string | null;
  coverUrl?: string | null;
  skripsi?: CoverSkripsi;
  className?: string;
  priority?: boolean;
}) {
  const [failed, setFailed] = useState(false);
  const [loaded, setLoaded] = useState(false);

  const coverSource = useMemo<CoverSkripsi>(
    () => skripsi ?? { id, coverUrl },
    [skripsi, id, coverUrl],
  );

  const src = resolveCover(coverSource);

  useEffect(() => {
    setFailed(false);
    setLoaded(false);
  }, [src]);

  if (!src || failed) {
    return (
      <GeneratedCover
        id={id}
        judul={judul}
        peminatan={peminatan}
        tahun={tahun}
        author={author}
        className={className}
      />
    );
  }

  return (
    <div
      className={cn(
        "relative aspect-[3/4] w-full overflow-hidden bg-navy-900",
        className,
      )}
    >
      <img
        key={src}
        src={src}
        alt={`Sampul skripsi: ${judul}`}
        width={600}
        height={800}
        loading={priority ? "eager" : "lazy"}
        decoding="async"
        fetchPriority={priority ? "high" : "auto"}
        onLoad={() => setLoaded(true)}
        onError={() => setFailed(true)}
        className={cn(
          "size-full object-cover transition-opacity duration-200",
          loaded ? "opacity-100" : "opacity-0",
        )}
      />
      <div
        className="pointer-events-none absolute inset-0 ring-1 ring-inset ring-white/10"
        aria-hidden="true"
      />
    </div>
  );
}
