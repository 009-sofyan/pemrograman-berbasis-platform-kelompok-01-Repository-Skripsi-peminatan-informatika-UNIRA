import { useEffect, useId, useRef, useState, type FormEvent } from "react";
import { createPortal } from "react-dom";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { FileText, PencilLine, Send, ShieldCheck, X } from "lucide-react";
import type { Skripsi } from "../../types";
import { useToast } from "../../contexts/ToastContext";
import { skripsiService } from "../../services/skripsiService";
import { CURRENT_YEAR } from "../../constants";
import {
  getApiErrorData,
  getApiErrorMessage,
  getApiErrorStatus,
} from "../../lib/errors";
import { formatDate } from "../../lib/format";
import { Input, Textarea } from "../ui/Input";
import { Button } from "../ui/Button";
import { Callout } from "../ui/Callout";

interface RevisionConflict {
  message?: string;
}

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

/**
 * Panel geser dari kanan untuk memperbaiki pengajuan yang ditolak. Data
 * diambil dari pengajuan aktif agar mahasiswa tidak perlu mengisi ulang.
 */
export function RevisiPengajuanPanel({
  open,
  skripsi,
  onClose,
  onSuccess,
}: {
  open: boolean;
  skripsi: Skripsi | null;
  onClose: () => void;
  onSuccess: () => void;
}) {
  const reduceMotion = useReducedMotion();
  const toast = useToast();
  const titleId = useId();
  const descriptionId = useId();
  const panelRef = useRef<HTMLDivElement>(null);
  const onCloseRef = useRef(onClose);
  const savingRef = useRef(false);
  const [judul, setJudul] = useState("");
  const [abstrak, setAbstrak] = useState("");
  const [tahun, setTahun] = useState("");
  const [errors, setErrors] = useState<{
    judul?: string;
    tahun?: string;
    form?: string;
  }>({});
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    onCloseRef.current = onClose;
  }, [onClose]);

  useEffect(() => {
    savingRef.current = saving;
  }, [saving]);

  useEffect(() => {
    if (!open || !skripsi) return;
    setJudul(skripsi.judul);
    setAbstrak(skripsi.abstrak ?? "");
    setTahun(String(skripsi.tahun));
    setErrors({});
  }, [open, skripsi]);

  useEffect(() => {
    if (!open) return;
    const previousOverflow = document.body.style.overflow;
    const previousActive = document.activeElement as HTMLElement | null;
    document.body.style.overflow = "hidden";

    const focusTimer = window.setTimeout(() => {
      panelRef.current
        ?.querySelector<HTMLElement>(
          "input:not([disabled]), textarea:not([disabled]), button:not([disabled]), [href]",
        )
        ?.focus();
    }, 80);

    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape" && !savingRef.current) {
        onCloseRef.current();
        return;
      }
      if (event.key !== "Tab") return;
      const focusable = panelRef.current?.querySelectorAll<HTMLElement>(
        "button:not([disabled]), [href], input:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex='-1'])",
      );
      if (!focusable || focusable.length === 0) return;
      const first = focusable[0];
      const last = focusable[focusable.length - 1];
      if (event.shiftKey && document.activeElement === first) {
        event.preventDefault();
        last.focus();
      } else if (!event.shiftKey && document.activeElement === last) {
        event.preventDefault();
        first.focus();
      }
    };

    document.addEventListener("keydown", onKeyDown);
    return () => {
      document.removeEventListener("keydown", onKeyDown);
      document.body.style.overflow = previousOverflow;
      window.clearTimeout(focusTimer);
      previousActive?.focus();
    };
  }, [open, onClose, saving]);

  const submit = async (event: FormEvent) => {
    event.preventDefault();
    if (!skripsi || saving) return;

    const nextErrors: { judul?: string; tahun?: string; form?: string } = {};
    const year = Number(tahun);

    if (!judul.trim()) {
      nextErrors.judul = "Judul skripsi wajib diisi.";
    } else if (judul.trim().length < 5) {
      nextErrors.judul = "Judul terlalu pendek, minimal 5 karakter.";
    }

    if (!tahun) {
      nextErrors.tahun = "Tahun wajib diisi.";
    } else if (
      !Number.isInteger(year) ||
      year < 1900 ||
      year > CURRENT_YEAR
    ) {
      nextErrors.tahun = `Tahun harus antara 1900 dan ${CURRENT_YEAR}.`;
    }

    setErrors(nextErrors);
    if (Object.values(nextErrors).some(Boolean)) return;

    setSaving(true);
    try {
      await skripsiService.revise(skripsi.id, {
        judul: judul.trim(),
        abstrak: abstrak.trim() ? abstrak.trim() : null,
        tahun: year,
      });
      toast.success(
        "Revisi berhasil dikirim",
        "Pengajuanmu kembali masuk antrean verifikasi Kaprodi.",
      );
      onSuccess();
      onClose();
    } catch (err) {
      const statusCode = getApiErrorStatus(err);
      const message = getApiErrorMessage(err);
      if (statusCode === 409) {
        toast.warning(
          "Status pengajuan sudah berubah",
          getApiErrorData<RevisionConflict>(err)?.message ??
            "Muat ulang status pengajuan sebelum mencoba lagi.",
        );
        onSuccess();
        onClose();
      } else {
        setErrors({ form: message });
        toast.error("Revisi gagal dikirim", message);
      }
    } finally {
      setSaving(false);
    }
  };

  const close = () => {
    if (!saving) onClose();
  };

  const panel = (
    <AnimatePresence>
      {open && skripsi ? (
        <motion.div
          className="fixed inset-0 z-[95] bg-[#03040A]/75 backdrop-blur-md"
          initial={reduceMotion ? false : { opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          transition={{ duration: 0.2 }}
          role="presentation"
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) close();
          }}
        >
          <motion.aside
            ref={panelRef}
            role="dialog"
            aria-modal="true"
            aria-labelledby={titleId}
            aria-describedby={descriptionId}
            initial={reduceMotion ? false : { x: "100%" }}
            animate={{ x: 0 }}
            exit={reduceMotion ? { opacity: 0 } : { x: "100%" }}
            transition={{ duration: 0.32, ease: [0.22, 1, 0.36, 1] }}
            className="glass absolute inset-y-0 right-0 flex w-full max-w-xl flex-col border-l border-white/10 shadow-elevated"
          >
            <div className="relative flex items-start gap-4 border-b border-white/10 px-5 py-5 sm:px-7">
              <span className="node-badge grid size-11 shrink-0 place-items-center rounded-xl text-white ring-1 ring-white/15">
                <PencilLine className="size-5" />
              </span>
              <div className="min-w-0 flex-1 pt-0.5">
                <h2
                  id={titleId}
                  className="font-display text-lg font-bold text-ink"
                >
                  Perbaiki pengajuan
                </h2>
                <p
                  id={descriptionId}
                  className="mt-1 text-xs leading-relaxed text-ink-soft"
                >
                  Perbarui data sesuai catatan Kaprodi. Revisi akan langsung
                  masuk kembali ke antrean verifikasi.
                </p>
              </div>
              <button
                type="button"
                onClick={close}
                disabled={saving}
                className="grid size-11 shrink-0 place-items-center rounded-full text-ink-soft transition hover:bg-white/[0.08] hover:text-ink focus:outline-none focus-visible:ring-2 focus-visible:ring-cyan-400 disabled:cursor-not-allowed disabled:opacity-50"
                aria-label="Tutup panel revisi"
              >
                <X className="size-4.5" />
              </button>
            </div>

            <form
              onSubmit={(event) => void submit(event)}
              className="flex min-h-0 flex-1 flex-col"
              noValidate
            >
              <div className="min-h-0 flex-1 space-y-5 overflow-y-auto px-5 py-5 sm:px-7">
                {skripsi.rejectionReason ? (
                  <Callout variant="danger" title="Catatan Kaprodi">
                    <p className="whitespace-pre-line break-words">
                      {skripsi.rejectionReason}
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
                ) : (
                  <Callout variant="info">
                    Kaprodi tidak menuliskan catatan khusus. Periksa kembali
                    judul, abstrak, tahun, dan berkas PDF sebelum mengirim
                    revisi.
                  </Callout>
                )}

                <Input
                  label="Judul skripsi"
                  value={judul}
                  onChange={(event) => {
                    setJudul(event.target.value);
                    setErrors((current) => ({ ...current, judul: undefined }));
                  }}
                  error={errors.judul}
                  hint={`${judul.length}/255 karakter`}
                  maxLength={255}
                  required
                />

                <Textarea
                  label="Abstrak"
                  value={abstrak}
                  onChange={(event) => setAbstrak(event.target.value)}
                  hint={`Opsional · ${abstrak.length}/3000 karakter`}
                  maxLength={3000}
                  className="min-h-40"
                />

                <Input
                  label="Tahun skripsi"
                  type="number"
                  min={1900}
                  max={CURRENT_YEAR}
                  value={tahun}
                  onChange={(event) => {
                    setTahun(event.target.value);
                    setErrors((current) => ({ ...current, tahun: undefined }));
                  }}
                  error={errors.tahun}
                  hint={`Maksimal ${CURRENT_YEAR}`}
                  required
                />

                <div className="flex items-start gap-3 rounded-2xl border border-white/10 bg-white/[0.03] p-3.5">
                  <span className="grid size-9 shrink-0 place-items-center rounded-xl bg-white/[0.05] text-slate-300 ring-1 ring-white/10">
                    <FileText className="size-4" />
                  </span>
                  <div className="min-w-0">
                    <p className="text-[10px] font-bold uppercase tracking-[0.12em] text-slate-500">
                      Berkas PDF yang diajukan
                    </p>
                    <p
                      className="mt-1 truncate text-xs font-bold text-ink"
                      title={skripsi.pdfFileName ?? undefined}
                    >
                      {skripsi.pdfFileName ?? "Berkas PDF tersimpan"}
                    </p>
                    <p className="mt-0.5 text-[10px] text-slate-500">
                      {formatFileSize(skripsi.pdfSize)}
                    </p>
                  </div>
                </div>

                <Callout variant="info" icon={ShieldCheck}>
                  Setelah dikirim, pengajuan tidak dapat diedit sampai Kaprodi
                  memberi keputusan baru.
                </Callout>

                {errors.form ? (
                  <Callout variant="danger" role="alert">
                    {errors.form}
                  </Callout>
                ) : null}
              </div>

              <div className="flex flex-wrap items-center justify-end gap-2 border-t border-white/10 bg-white/[0.03] px-5 py-4 sm:px-7">
                <Button
                  variant="secondary"
                  onClick={close}
                  disabled={saving}
                >
                  Batal
                </Button>
                <Button
                  type="submit"
                  icon={<Send />}
                  loading={saving}
                >
                  Kirim Revisi
                </Button>
              </div>
            </form>
          </motion.aside>
        </motion.div>
      ) : null}
    </AnimatePresence>
  );

  if (typeof document === "undefined") return null;
  return createPortal(panel, document.body);
}
