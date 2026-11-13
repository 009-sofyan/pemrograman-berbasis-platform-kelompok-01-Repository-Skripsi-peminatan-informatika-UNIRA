import { useRef, useState, type ChangeEvent } from "react";
import { Link } from "react-router-dom";
import { motion, useReducedMotion } from "motion/react";
import {
  CalendarDays,
  Check,
  Circle,
  Clock3,
  FileText,
  PencilLine,
  RefreshCw,
  UploadCloud,
  X,
} from "lucide-react";
import type { Skripsi, SkripsiStatus } from "../../types";
import { useToast } from "../../contexts/ToastContext";
import { skripsiService } from "../../services/skripsiService";
import { getApiErrorMessage } from "../../lib/errors";
import { formatDate } from "../../lib/format";
import { cn } from "../../lib/cn";
import { Card } from "../ui/Card";
import { Badge } from "../ui/Badge";
import { Button } from "../ui/Button";
import { Callout } from "../ui/Callout";
import { PeminatanBadge } from "../ui/PeminatanBadge";
import { Skeleton } from "../ui/Skeleton";
import { SkripsiCover } from "./SkripsiCover";
import { SkripsiPdfButton } from "./SkripsiPdfButton";

const COVER_MAX_SIZE = 2 * 1024 * 1024;
const COVER_MIME_TYPES = new Set(["image/jpeg", "image/png", "image/webp"]);

type DecidedStatus = Exclude<SkripsiStatus, "draft">;

const STATUS_VIEW: Record<
  DecidedStatus,
  {
    label: string;
    description: string;
    badge: string;
    dot: string;
    accent: string;
  }
> = {
  diajukan: {
    label: "Menunggu Verifikasi",
    description:
      "Pengajuanmu sudah diterima dan sedang ditinjau oleh Kaprodi.",
    badge: "bg-amber-400/10 text-amber-800 ring-amber-300/25",
    dot: "bg-amber-300 shadow-[0_0_12px_rgba(252,211,77,0.8)]",
    accent: "from-amber-400 to-orange-300",
  },
  disetujui: {
    label: "Disetujui",
    description:
      "Skripsi kamu sudah diverifikasi dan terbit di repository Informatika UNIRA.",
    badge: "bg-emerald-400/10 text-emerald-100 ring-emerald-300/25",
    dot: "bg-emerald-300 shadow-[0_0_12px_rgba(110,231,183,0.8)]",
    accent: "from-emerald-400 to-cyan-300",
  },
  ditolak: {
    label: "Perlu Diperbaiki",
    description:
      "Pengajuan ditolak. Perbaiki data sesuai catatan Kaprodi lalu ajukan revisi.",
    badge: "bg-rose-400/10 text-rose-800 ring-rose-300/25",
    dot: "bg-rose-300 shadow-[0_0_12px_rgba(253,164,175,0.8)]",
    accent: "from-rose-400 to-orange-300",
  },
};

function formatFileSize(bytes: number | null | undefined): string {
  if (!bytes || bytes <= 0) return "Ukuran tidak tersedia";
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) {
    return `${new Intl.NumberFormat("id-ID", {
      maximumFractionDigits: 1,
    }).format(bytes / 1024)} KB`;
  }
  return `${new Intl.NumberFormat("id-ID", {
    maximumFractionDigits: 1,
  }).format(bytes / (1024 * 1024))} MB`;
}

function validateCover(file: File): string | null {
  const hasMime = COVER_MIME_TYPES.has(file.type);
  const hasExtension = /\.(?:jpe?g|png|webp)$/i.test(file.name);

  if (!hasMime || !hasExtension) {
    return "Format sampul harus JPG, PNG, atau WEBP.";
  }
  if (file.size === 0) return "File sampul kosong tidak dapat diunggah.";
  if (file.size > COVER_MAX_SIZE) return "Ukuran sampul maksimal 2 MB.";
  return null;
}

/**
 * Kartu status pengajuan aktif. Selain ringkasan status, kartu ini menjadi
 * tempat mengganti sampul dan membuka alur revisi untuk pengajuan ditolak.
 */
export function StatusPengajuanCard({
  skripsi,
  onRefresh,
  onRevise,
}: {
  skripsi: Skripsi;
  onRefresh: () => void;
  onRevise: () => void;
}) {
  const reduceMotion = useReducedMotion();
  const toast = useToast();
  const inputRef = useRef<HTMLInputElement>(null);
  const [uploadingCover, setUploadingCover] = useState(false);

  const status: DecidedStatus =
    skripsi.status === "draft" ? "diajukan" : skripsi.status;
  const config = STATUS_VIEW[status];
  const rejected = status === "ditolak";
  const approved = status === "disetujui";
  const submittedDate = skripsi.submissionDate ?? skripsi.createdAt;

  const uploadCover = async (event: ChangeEvent<HTMLInputElement>) => {
    const file = event.target.files?.[0];
    event.target.value = "";
    if (!file) return;

    const validation = validateCover(file);
    if (validation) {
      toast.warning("Sampul belum sesuai", validation);
      return;
    }

    setUploadingCover(true);
    try {
      await skripsiService.uploadCover(skripsi.id, file);
      toast.success(
        "Sampul diperbarui",
        "Sampul baru langsung tersimpan di server dan tampil di semua halaman.",
      );
      onRefresh();
    } catch (err) {
      toast.error("Sampul gagal diunggah", getApiErrorMessage(err));
    } finally {
      setUploadingCover(false);
    }
  };

  const progress = approved ? 1 : 1 / 3;
  const steps = [
    { label: "Diajukan", state: "done" as const },
    {
      label: "Diverifikasi",
      state: approved ? ("done" as const) : rejected ? ("failed" as const) : ("current" as const),
    },
    {
      label: "Terbit",
      state: approved ? ("done" as const) : ("upcoming" as const),
    },
  ];

  return (
    <motion.div
      initial={reduceMotion ? false : { opacity: 0, y: 16 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.45, ease: [0.22, 1, 0.36, 1] }}
      className="mx-auto w-full max-w-[960px]"
    >
      <Card className="overflow-hidden p-6 md:p-8">
        <div className="grid gap-6 md:grid-cols-[220px_minmax(0,1fr)] md:gap-8">
          <div className="mx-auto w-36 shrink-0 sm:w-40 md:mx-0 md:w-full">
            <div className="overflow-hidden rounded-2xl ring-1 ring-white/10">
              <SkripsiCover
                skripsi={skripsi}
                id={skripsi.id}
                judul={skripsi.judul}
                peminatan={skripsi.peminatan}
                tahun={skripsi.tahun}
                author={skripsi.namaMahasiswa}
                coverUrl={skripsi.coverUrl}
                priority
              />
            </div>
            <input
              ref={inputRef}
              type="file"
              accept="image/jpeg,image/png,image/webp,.jpg,.jpeg,.png,.webp"
              className="sr-only"
              aria-label="Pilih sampul skripsi"
              onChange={(event) => void uploadCover(event)}
            />
            <Button
              variant="secondary"
              size="sm"
              icon={<UploadCloud />}
              loading={uploadingCover}
              className="mt-3 w-full"
              onClick={() => inputRef.current?.click()}
            >
              Ganti sampul
            </Button>
            <p className="mt-2 text-center text-[10px] leading-relaxed text-slate-500">
              JPG/PNG/WEBP · maks 2 MB · 3:4
            </p>
          </div>

          <div className="min-w-0">
            <div className="flex flex-wrap items-center gap-2">
              <motion.span
                initial={reduceMotion ? false : { opacity: 0, scale: 0.92 }}
                animate={{ opacity: 1, scale: 1 }}
                transition={{ duration: 0.35, ease: [0.22, 1, 0.36, 1] }}
                className={cn(
                  "inline-flex min-h-8 items-center gap-2 rounded-full px-3 py-1.5 text-xs font-bold ring-1 ring-inset",
                  config.badge,
                )}
              >
                <span
                  className={cn("size-2 rounded-full", config.dot)}
                  aria-hidden="true"
                />
                {config.label}
              </motion.span>
              <Badge tone="slate" size="sm">
                ID #{skripsi.id}
              </Badge>
            </div>

            <h2
              title={skripsi.judul}
              className="mt-4 line-clamp-3 min-w-0 break-words font-display text-xl font-extrabold leading-snug text-ink sm:text-2xl"
            >
              {skripsi.judul}
            </h2>
            <p className="mt-2 max-w-2xl text-sm leading-relaxed text-ink-soft">
              {config.description}
            </p>

            <div className="mt-4 flex flex-wrap items-center gap-2 text-[11px] text-slate-400">
              <PeminatanBadge value={skripsi.peminatan} size="xs" />
              <span className="inline-flex min-w-0 items-center gap-1.5">
                <CalendarDays className="size-3.5 shrink-0" />
                Diajukan {formatDate(submittedDate)}
              </span>
              {skripsi.namaMahasiswa ? (
                <span className="inline-flex min-w-0 items-center gap-1.5">
                  <span className="size-1 rounded-full bg-white/25" />
                  <span className="truncate">{skripsi.namaMahasiswa}</span>
                </span>
              ) : null}
            </div>

            <div className="mt-5 rounded-2xl border border-white/10 bg-white/[0.03] p-4">
              <div className="relative pt-1">
                <div className="absolute inset-x-3 top-4 h-0.5 rounded-full bg-white/10" />
                <div
                  className={cn(
                    "absolute left-3 top-4 h-0.5 w-[calc(100%-1.5rem)] origin-left rounded-full bg-gradient-to-r transition-transform duration-[600ms] ease-out motion-reduce:transition-none",
                    config.accent,
                  )}
                  style={{ transform: `scaleX(${progress})` }}
                  aria-hidden="true"
                />
                <ol className="relative flex items-start justify-between gap-2">
                  {steps.map((item) => {
                    const icon =
                      item.state === "done" ? (
                        <Check className="size-3.5" />
                      ) : item.state === "failed" ? (
                        <X className="size-3.5" />
                      ) : item.state === "current" ? (
                        <Clock3 className="size-3.5" />
                      ) : (
                        <Circle className="size-3.5" />
                      );

                    return (
                      <li
                        key={item.label}
                        className="flex min-w-0 flex-1 flex-col items-center gap-2 text-center"
                      >
                        <span
                          className={cn(
                            "grid size-7 place-items-center rounded-full border text-[10px] font-extrabold",
                            item.state === "done" &&
                              "border-emerald-300/40 bg-emerald-400/15 text-emerald-200",
                            item.state === "current" &&
                              "border-amber-300/40 bg-amber-400/15 text-amber-800",
                            item.state === "failed" &&
                              "border-rose-300/40 bg-rose-400/15 text-rose-800",
                            item.state === "upcoming" &&
                              "border-white/10 bg-white/[0.03] text-slate-500",
                          )}
                        >
                          {icon}
                        </span>
                        <span
                          className={cn(
                            "text-[10px] font-bold leading-tight",
                            item.state === "upcoming"
                              ? "text-slate-500"
                              : "text-slate-200",
                          )}
                        >
                          {item.label}
                        </span>
                      </li>
                    );
                  })}
                </ol>
              </div>
            </div>

            <div className="mt-4 flex flex-col gap-3 rounded-2xl border border-white/10 bg-white/[0.03] p-3.5 sm:flex-row sm:items-center sm:justify-between">
              <div className="flex min-w-0 items-center gap-2.5">
                <span className="grid size-9 shrink-0 place-items-center rounded-xl bg-white/[0.05] text-slate-300 ring-1 ring-white/10">
                  <FileText className="size-4" />
                </span>
                <div className="min-w-0">
                  <p
                    className="truncate text-xs font-bold text-ink"
                    title={skripsi.pdfFileName ?? undefined}
                  >
                    {skripsi.pdfFileName ?? "Berkas PDF belum tersedia"}
                  </p>
                  <p className="mt-0.5 text-[10px] text-slate-500">
                    {formatFileSize(skripsi.pdfSize)}
                  </p>
                </div>
              </div>
              {skripsi.fileUrl ? (
                <SkripsiPdfButton
                  id={skripsi.id}
                  title={skripsi.judul}
                  mode="open"
                  variant="secondary"
                  size="sm"
                  label="Lihat PDF"
                />
              ) : (
                <span className="text-[10px] font-semibold text-amber-300/90">
                  PDF belum diunggah
                </span>
              )}
            </div>

            {status === "diajukan" ? (
              <Callout variant="warning" className="mt-4">
                Kamu tidak bisa mengajukan skripsi lain selama pengajuan ini
                aktif
              </Callout>
            ) : null}

            {rejected ? (
              <>
                <Callout
                  variant="danger"
                  title="Catatan Kaprodi"
                  className="mt-4"
                >
                  <p className="whitespace-pre-line break-words">
                    {skripsi.rejectionReason ||
                      "Kaprodi tidak menuliskan catatan khusus. Periksa kembali data dan berkas sebelum mengajukan revisi."}
                  </p>
                  <p className="mt-2 opacity-80">
                    {skripsi.reviewerName
                      ? `Ditinjau oleh ${skripsi.reviewerName}`
                      : "Ditinjau Kaprodi"}{" "}
                    ·{" "}
                    {formatDate(
                      skripsi.reviewedAt ??
                        skripsi.submissionDate ??
                        skripsi.createdAt,
                    )}
                  </p>
                </Callout>
                <Button
                  variant="gold"
                  size="md"
                  icon={<PencilLine />}
                  className="mt-4 w-full sm:w-auto"
                  onClick={onRevise}
                >
                  Perbaiki dan Ajukan Revisi
                </Button>
              </>
            ) : null}

            <div className="mt-5 flex flex-wrap items-center gap-2 border-t border-white/10 pt-4">
              <Link
                to={`/repository/${skripsi.id}`}
                className="inline-flex h-11 items-center justify-center rounded-full border border-white/15 bg-white/[0.04] px-4 text-xs font-semibold text-white transition hover:border-white/25 hover:bg-white/[0.08] focus:outline-none focus-visible:ring-2 focus-visible:ring-gold-400"
              >
                Lihat detail pengajuan
              </Link>
              <Button
                variant="ghost"
                size="sm"
                icon={<RefreshCw />}
                onClick={onRefresh}
              >
                Muat ulang status
              </Button>
            </div>
          </div>
        </div>
      </Card>
    </motion.div>
  );
}

export function StatusPengajuanSkeleton() {
  return (
    <div
      className="mx-auto w-full max-w-[960px]"
      aria-label="Memuat status pengajuan"
      aria-busy="true"
    >
      <Card className="overflow-hidden p-6 md:p-8">
        <div className="grid gap-6 md:grid-cols-[220px_minmax(0,1fr)] md:gap-8">
          <div className="mx-auto w-36 sm:w-40 md:mx-0 md:w-full">
            <Skeleton className="aspect-[3/4] w-full rounded-2xl" />
            <Skeleton className="mt-3 h-10 w-full rounded-full" />
          </div>
          <div className="min-w-0 space-y-4">
            <Skeleton className="h-8 w-44 rounded-full" />
            <Skeleton className="h-7 w-4/5" />
            <Skeleton className="h-4 w-full" />
            <Skeleton className="h-4 w-2/3" />
            <Skeleton className="h-24 w-full rounded-2xl" />
            <Skeleton className="h-16 w-full rounded-2xl" />
            <div className="flex gap-2 border-t border-white/10 pt-4">
              <Skeleton className="h-11 w-44 rounded-full" />
              <Skeleton className="h-10 w-36 rounded-full" />
            </div>
          </div>
        </div>
      </Card>
    </div>
  );
}
