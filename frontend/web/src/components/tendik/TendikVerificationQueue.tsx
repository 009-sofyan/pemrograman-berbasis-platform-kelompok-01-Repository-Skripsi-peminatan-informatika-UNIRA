import { useEffect, useState } from "react";
import {
  CheckCircle2,
  ClipboardCheck,
  Inbox,
  Link2,
  RefreshCw,
  RotateCcw,
  Search,
  ShieldCheck,
  UserRound,
  X,
  XCircle,
} from "lucide-react";
import type {
  AccountStatus,
  RegistrationItem,
  SimatLinkRequestItem,
  VerificationQueueCategory,
  VerificationQueueItem,
} from "../../types";
import type { Tone } from "../../constants";
import { PROGRAM_STUDI_DEFAULT, ROLE_META } from "../../constants";
import { useApiQuery } from "../../hooks/useApiQuery";
import { useDebouncedValue } from "../../hooks/useDebouncedValue";
import { useToast } from "../../contexts/ToastContext";
import { getApiErrorMessage } from "../../lib/errors";
import { formatDate } from "../../lib/format";
import { cn } from "../../lib/cn";
import { tendikService } from "../../services/tendikService";
import { Avatar } from "../ui/Avatar";
import { Callout } from "../ui/Callout";
import { Badge } from "../ui/Badge";
import { Button } from "../ui/Button";
import { Card } from "../ui/Card";
import { EmptyState } from "../ui/EmptyState";
import { Input, Textarea } from "../ui/Input";
import { Modal } from "../ui/Modal";
import { Pagination } from "../ui/Pagination";
import { SelectMenu } from "../ui/SelectMenu";
import { TableSkeleton } from "../ui/Skeleton";

const PAGE_SIZE = 8;

const STATUS_META: Record<
  AccountStatus,
  { label: string; tone: Tone; description: string }
> = {
  ACTIVE: {
    label: "Aktif",
    tone: "sa",
    description: "Sudah diverifikasi dan dapat masuk",
  },
  PENDING_VERIFICATION: {
    label: "Menunggu",
    tone: "amber",
    description: "Menunggu verifikasi Tendik",
  },
  REJECTED: {
    label: "Ditolak",
    tone: "rose",
    description: "Permintaan tidak disetujui",
  },
};

const CATEGORY_META: Record<
  "LOKAL" | "SIMAT",
  { label: string; tone: Tone; description: string }
> = {
  LOKAL: {
    label: "Registrasi Lokal",
    tone: "sky",
    description: "Pendaftaran akun manual melalui formulir publik",
  },
  SIMAT: {
    label: "SIMAT UNIRA",
    tone: "violet",
    description: "Pengajuan penautan identitas SIMAT terverifikasi",
  },
};

const CATEGORY_TABS: Array<{
  value: VerificationQueueCategory;
  label: string;
  hint: string;
}> = [
  {
    value: "SEMUA",
    label: "Semua",
    hint: "Gabungan registrasi lokal dan SIMAT UNIRA tanpa duplikasi",
  },
  {
    value: "LOKAL",
    label: "Registrasi Lokal",
    hint: "Pendaftaran akun mahasiswa secara manual",
  },
  {
    value: "SIMAT",
    label: "SIMAT UNIRA",
    hint: "Permintaan penautan identitas SIMAT, baik akun baru maupun lama",
  },
];

const STATUS_OPTIONS = [
  { value: "PENDING_VERIFICATION", label: "Menunggu verifikasi" },
  { value: "ACTIVE", label: "Aktif / Disetujui" },
  { value: "REJECTED", label: "Ditolak" },
  { value: "", label: "Semua status" },
];

const BASE_PRODI = [
  "Informatika",
  "Teknik Informatika",
  "Sistem Informasi",
  "Teknik Komputer",
  "Teknik Industri",
  "Teknik Sipil",
];

function prodiOptions(claim: string | null) {
  const values =
    claim && !BASE_PRODI.includes(claim)
      ? [claim, ...BASE_PRODI]
      : BASE_PRODI;

  return values.map((value) => ({ value, label: value }));
}

function statusMetaFor(
  status: AccountStatus,
  kategori?: "LOKAL" | "SIMAT",
) {
  if (kategori === "SIMAT" && status === "ACTIVE") {
    return { ...STATUS_META.ACTIVE, label: "Disetujui" };
  }
  return STATUS_META[status];
}

function itemNama(item: VerificationQueueItem): string {
  return item.kategori === "LOKAL"
    ? item.registration.nama
    : item.link.simatNama;
}

function itemEmail(item: VerificationQueueItem): string {
  return item.kategori === "LOKAL"
    ? item.registration.email
    : item.link.simatEmail;
}

function itemAccountId(item: VerificationQueueItem): number | null {
  return item.kategori === "LOKAL"
    ? item.registration.id
    : item.link.target?.id ?? item.link.targetUserId;
}

function itemCreatedAt(item: VerificationQueueItem): string | null {
  return item.kategori === "LOKAL"
    ? item.registration.createdAt
    : item.link.requestedAt;
}

function itemRejectReason(item: VerificationQueueItem): string | null {
  return item.kategori === "LOKAL"
    ? item.registration.rejectReason
    : item.link.rejectReason;
}

function StatusBadge({ item }: { item: VerificationQueueItem }) {
  const meta = statusMetaFor(item.status, item.kategori);
  return (
    <Badge tone={meta.tone} size="xs" dot title={meta.description}>
      {meta.label}
    </Badge>
  );
}

function CategoryBadge({ item }: { item: VerificationQueueItem }) {
  const meta = CATEGORY_META[item.kategori];
  const icon =
    item.kategori === "SIMAT" ? (
      <Link2 className="size-3" aria-hidden="true" />
    ) : (
      <UserRound className="size-3" aria-hidden="true" />
    );

  return (
    <Badge tone={meta.tone} size="xs" title={meta.description}>
      {icon}
      {meta.label}
    </Badge>
  );
}

export function TendikVerificationQueue() {
  const toast = useToast();
  const [category, setCategory] =
    useState<VerificationQueueCategory>("SEMUA");
  const [search, setSearch] = useState("");
  const debouncedSearch = useDebouncedValue(search, 300);
  const [status, setStatus] = useState<AccountStatus | "">(
    "PENDING_VERIFICATION",
  );
  const [page, setPage] = useState(1);
  const [approveTarget, setApproveTarget] =
    useState<VerificationQueueItem | null>(null);
  const [rejectTarget, setRejectTarget] =
    useState<VerificationQueueItem | null>(null);
  const [removingUid, setRemovingUid] = useState<string | null>(null);

  const query = useApiQuery(
    () =>
      tendikService.listVerificationQueue({
        kategori: category,
        status: status || undefined,
        q: debouncedSearch.trim() || undefined,
        page,
        limit: PAGE_SIZE,
      }),
    [category, status, debouncedSearch, page],
  );

  useEffect(() => {
    setPage(1);
  }, [debouncedSearch]);

  const items = query.data?.data ?? [];
  const counts = query.data?.counts ?? {
    ACTIVE: 0,
    PENDING_VERIFICATION: 0,
    REJECTED: 0,
  };
  const pendingByCategory = query.data?.pendingByCategory ?? {
    SEMUA: 0,
    LOKAL: 0,
    SIMAT: 0,
  };
  const total = query.data?.total ?? 0;
  const pendingCount = counts.PENDING_VERIFICATION;
  const activeTab =
    CATEGORY_TABS.find((tab) => tab.value === category) ?? CATEGORY_TABS[0];

  const changeCategory = (next: VerificationQueueCategory) => {
    if (next === category) return;
    setCategory(next);
    setPage(1);
  };

  const changeStatus = (next: AccountStatus | "") => {
    if (next === status) return;
    setStatus(next);
    setPage(1);
  };

  const resetFilters = () => {
    setSearch("");
    setStatus("PENDING_VERIFICATION");
    setPage(1);
  };

  const hasFilters =
    search.trim().length > 0 || status !== "PENDING_VERIFICATION";

  const removeRow = (uid: string) => {
    if (items.length === 1 && page > 1) {
      setPage((current) => current - 1);
      return;
    }

    setRemovingUid(uid);
    window.setTimeout(() => {
      setRemovingUid(null);
      query.refetch();
    }, 280);
  };

  const handleApproved = (item: VerificationQueueItem) => {
    if (item.kategori === "LOKAL") {
      toast.success(
        "Pendaftaran disetujui",
        `${item.registration.nama} sekarang dapat masuk dan mengajukan skripsi.`,
      );
    } else if (item.link.isNewAccount) {
      toast.success(
        "Akun SIMAT diaktifkan",
        `${item.link.simatNama} kini dapat masuk menggunakan SIMAT.`,
      );
    } else {
      toast.success(
        "Identitas SIMAT ditautkan",
        `Akun ${item.link.target?.email ?? item.link.simatEmail} kini dapat masuk menggunakan SIMAT.`,
      );
    }
    setApproveTarget(null);
    removeRow(item.uid);
  };

  const handleRejected = (item: VerificationQueueItem) => {
    if (item.kategori === "LOKAL") {
      toast.success(
        "Pendaftaran ditolak",
        `Akun ${item.registration.email} tidak diaktifkan. Alasan penolakan tersimpan.`,
      );
    } else {
      toast.success(
        "Permintaan penautan ditolak",
        `${item.link.simatNama} (${item.link.providerUserId}) tidak ditautkan. Alasan tersimpan.`,
      );
    }
    setRejectTarget(null);
    removeRow(item.uid);
  };

  return (
    <Card padded={false} className="overflow-hidden">
      <div className="relative overflow-hidden rounded-t-panel bg-navy-950 px-4 py-6 text-white sm:px-6 md:px-8 md:py-8">
        <div
          className="pointer-events-none absolute inset-0 bg-[radial-gradient(circle_at_12%_0%,rgba(34,211,238,0.16),transparent_38%),radial-gradient(circle_at_88%_100%,rgba(139,92,246,0.2),transparent_42%)]"
          aria-hidden="true"
        />
        <div
          className="pointer-events-none absolute inset-0 surface-grid opacity-[0.07]"
          aria-hidden="true"
        />
        <div className="relative flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between">
          <div className="min-w-0">
            <p className="flex items-center gap-2 text-[10px] font-bold uppercase tracking-[0.2em] text-gold-300">
              <span className="size-1.5 rounded-full bg-gold-400" />
              Verifikasi mahasiswa
            </p>
            <h2 className="mt-2 font-display text-xl font-extrabold tracking-tight sm:text-2xl">
              Antrean Verifikasi Mahasiswa
            </h2>
            <p className="mt-1.5 max-w-2xl text-xs leading-relaxed text-white/60 sm:text-sm">
              Satu antrean untuk registrasi lokal dan integrasi SIMAT UNIRA.
              Identitas SIMAT yang terverifikasi diproses melalui alur
              persetujuan SIMAT agar aktivasi akun, data mahasiswa, dan
              penautan identitas berjalan transaksional.
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <Badge tone="amber" size="sm" dot>
              {pendingCount} menunggu
            </Badge>
            <span className="inline-flex items-center gap-1.5 rounded-full border border-white/10 bg-white/[0.05] px-3 py-1.5 text-[10px] font-semibold text-white/60">
              <ClipboardCheck className="size-3.5" aria-hidden="true" />
              Total {items.length === 0 && total === 0 ? "0" : total} pada
              filter
            </span>
          </div>
        </div>
      </div>

      <div className="border-b border-white/10 bg-white/[0.02] px-4 pt-4 sm:px-6 md:px-8">
        <div
          className="flex flex-wrap gap-1.5"
          role="tablist"
          aria-label="Kategori antrean verifikasi mahasiswa"
        >
          {CATEGORY_TABS.map((tab) => {
            const active = category === tab.value;
            const pending = pendingByCategory[tab.value] ?? 0;

            return (
              <button
                key={tab.value}
                type="button"
                role="tab"
                aria-selected={active}
                title={tab.hint}
                onClick={() => changeCategory(tab.value)}
                className={cn(
                  "relative inline-flex items-center gap-2 rounded-t-input border-b-2 px-3.5 pb-3 pt-2 text-xs font-bold transition",
                  active
                    ? "border-cyan-300 text-white"
                    : "border-transparent text-ink-soft hover:bg-white/[0.04] hover:text-ink",
                )}
              >
                {tab.value === "LOKAL" ? (
                  <UserRound className="size-3.5" aria-hidden="true" />
                ) : tab.value === "SIMAT" ? (
                  <Link2 className="size-3.5" aria-hidden="true" />
                ) : (
                  <Inbox className="size-3.5" aria-hidden="true" />
                )}
                {tab.label}
                {pending > 0 ? (
                  <span
                    className={cn(
                      "rounded-full px-1.5 py-0.5 text-[9px] font-extrabold",
                      active
                        ? "bg-cyan-300/20 text-cyan-100"
                        : "bg-white/[0.07] text-ink-soft",
                    )}
                  >
                    {pending}
                  </span>
                ) : null}
              </button>
            );
          })}
        </div>
      </div>

      <div className="border-b border-white/10 bg-white/[0.02] px-4 pt-5 sm:px-6 md:px-8 md:pt-6">
        <p className="mb-3 text-[11px] leading-relaxed text-ink-soft">
          {activeTab.hint}
        </p>
        <div className="flex flex-col gap-2.5 pb-4 sm:flex-row sm:items-end">
          <Input
            label="Cari mahasiswa"
            placeholder="Nama, email, atau NIM"
            icon={Search}
            value={search}
            onChange={(event) => setSearch(event.target.value)}
            wrapperClassName="min-w-0 flex-1"
            className="text-[13px] sm:text-sm"
            rightElement={
              search ? (
                <button
                  type="button"
                  onClick={() => setSearch("")}
                  className="grid size-8 place-items-center rounded-lg text-ink-faint transition hover:bg-white/[0.08] hover:text-ink"
                  aria-label="Hapus pencarian"
                >
                  <X className="size-3.5" />
                </button>
              ) : null
            }
          />
          <div className="flex items-end gap-2">
            <SelectMenu
              label="Status"
              value={status}
              options={STATUS_OPTIONS}
              onChange={(value) =>
                changeStatus(value as AccountStatus | "")
              }
              className="min-w-[170px]"
              align="right"
            />
            <Button
              variant="secondary"
              icon={<RotateCcw />}
              onClick={resetFilters}
              disabled={!hasFilters && page === 1}
              className="shrink-0"
            >
              Reset
            </Button>
          </div>
        </div>
      </div>

      {query.error ? (
        <div className="p-6 md:p-8">
          <EmptyState
            compact
            icon={<UserRound className="size-5" />}
            title="Gagal memuat antrean verifikasi"
            description={query.error}
            action={
              <Button
                variant="secondary"
                size="sm"
                icon={<RefreshCw />}
                onClick={query.refetch}
              >
                Coba lagi
              </Button>
            }
          />
        </div>
      ) : query.loading ? (
        <div className="p-6 md:p-8">
          <TableSkeleton rows={4} />
        </div>
      ) : items.length === 0 ? (
        <div className="p-6 md:p-8">
          <EmptyState
            compact
            icon={<Inbox className="size-5" />}
            title={
              hasFilters
                ? "Tidak ada mahasiswa yang cocok"
                : "Antrean verifikasi kosong"
            }
            description={
              hasFilters
                ? "Coba ubah kategori, kata kunci, atau status untuk melihat data lain."
                : category === "SIMAT"
                  ? "Permintaan penautan dari login SIMAT akan muncul di sini untuk ditinjau Tendik."
                  : "Semua pendaftaran mahasiswa sudah diproses. Antrean baru akan muncul di sini."
            }
            action={
              hasFilters ? (
                <Button
                  variant="secondary"
                  size="sm"
                  icon={<RotateCcw />}
                  onClick={resetFilters}
                >
                  Reset filter
                </Button>
              ) : undefined
            }
          />
        </div>
      ) : (
        <>
          <div className="hidden overflow-x-auto lg:block">
            <table className="w-full min-w-[1080px] text-left">
              <thead>
                <tr className="table-head">
                  <th className="px-6 py-2.5 font-bold">Mahasiswa</th>
                  <th className="px-3 py-2.5 font-bold">Kategori</th>
                  <th className="px-3 py-2.5 font-bold">Data Akademik</th>
                  <th className="px-3 py-2.5 font-bold">Diajukan</th>
                  <th className="px-3 py-2.5 font-bold">Status</th>
                  <th className="px-3 py-2.5 text-right font-bold">Aksi</th>
                </tr>
              </thead>
              <tbody>
                {items.map((item) => {
                  const reason = itemRejectReason(item);
                  const accountId = itemAccountId(item);

                  return (
                    <tr
                      key={item.uid}
                      className={cn(
                        "table-row",
                        removingUid === item.uid &&
                          "translate-y-1 opacity-0 transition-all duration-300",
                      )}
                    >
                      <td className="px-6 py-3">
                        <div className="flex min-w-0 items-center gap-2.5">
                          <Avatar name={itemNama(item)} size="sm" />
                          <div className="min-w-0">
                            <p className="truncate text-xs font-bold text-ink">
                              {itemNama(item)}
                            </p>
                            <p className="mt-0.5 max-w-[210px] truncate text-[10px] text-ink-soft">
                              {itemEmail(item)}
                            </p>
                            <p className="mt-0.5 text-[10px] text-ink-faint">
                              {accountId
                                ? `Akun #${accountId}`
                                : "Belum terpetakan ke akun"}
                            </p>
                          </div>
                        </div>
                      </td>
                      <td className="px-3 py-3">
                        <CategoryBadge item={item} />
                        {item.kategori === "SIMAT" ? (
                          <p className="mt-1 text-[10px] font-semibold text-ink-faint">
                            {item.link.isNewAccount
                              ? "Akun baru SIMAT"
                              : "Akun lama"}
                          </p>
                        ) : (
                          <p className="mt-1 text-[10px] font-semibold text-ink-faint">
                            Formulir manual
                          </p>
                        )}
                      </td>
                      <td className="px-3 py-3">
                        {item.kategori === "LOKAL" ? (
                          <>
                            <p className="text-[11px] font-bold text-ink">
                              {item.registration.nimClaim ?? "—"}
                            </p>
                            <p className="mt-0.5 max-w-[190px] truncate text-[10px] text-ink-faint">
                              {item.registration.programStudiClaim ??
                                "Prodi belum diisi"}
                            </p>
                          </>
                        ) : (
                          <>
                            <p className="text-[11px] font-bold text-ink">
                              {item.link.providerUserId} ·{" "}
                              {item.link.simatProgramStudi}
                            </p>
                            <p className="mt-0.5 text-[10px] text-ink-faint">
                              Status akademik:{" "}
                              {item.link.simatStatusAkademik}
                            </p>
                            {item.link.target ? (
                              <p className="mt-0.5 max-w-[220px] truncate text-[10px] text-ink-faint">
                                Tujuan: {item.link.target.nama} (
                                {item.link.target.email}) ·{" "}
                                {ROLE_META[item.link.target.role].label} ·{" "}
                                {item.link.target.nim ??
                                  item.link.target.claimNim ??
                                  "Tanpa NIM"}
                              </p>
                            ) : (
                              <p className="mt-0.5 text-[10px] font-semibold text-rose-300/80">
                                Belum ada akun target
                              </p>
                            )}
                          </>
                        )}
                      </td>
                      <td className="px-3 py-3 text-[11px] font-semibold text-ink-soft">
                        {formatDate(itemCreatedAt(item))}
                      </td>
                      <td className="px-3 py-3">
                        <StatusBadge item={item} />
                        {reason ? (
                          <p
                            className="mt-1 max-w-[150px] truncate text-[9px] text-rose-300/80"
                            title={reason}
                          >
                            {reason}
                          </p>
                        ) : null}
                      </td>
                      <td className="px-3 py-3 text-right">
                        {item.status === "PENDING_VERIFICATION" ? (
                          <div className="flex items-center justify-end gap-1">
                            <Button
                              variant="mint"
                              size="sm"
                              icon={<CheckCircle2 />}
                              onClick={() => setApproveTarget(item)}
                              disabled={
                                item.kategori === "SIMAT" &&
                                !item.link.target
                              }
                              aria-label={`Setujui ${itemNama(item)}`}
                            >
                              {item.kategori === "SIMAT" &&
                              item.link.isNewAccount
                                ? "Aktifkan & tautkan"
                                : "Setujui"}
                            </Button>
                            <Button
                              variant="ghost"
                              size="sm"
                              icon={<XCircle />}
                              onClick={() => setRejectTarget(item)}
                              className="text-rose-300 hover:bg-rose-400/10 hover:text-rose-200"
                              aria-label={`Tolak ${itemNama(item)}`}
                            >
                              Tolak
                            </Button>
                          </div>
                        ) : (
                          <span className="inline-flex items-center gap-1 pr-2 text-[10px] font-semibold text-ink-faint">
                            <ShieldCheck
                              className="size-3.5"
                              aria-hidden="true"
                            />
                            Sudah diproses
                          </span>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          <div className="grid gap-3 p-6 md:p-8 lg:hidden">
            {items.map((item) => {
              const reason = itemRejectReason(item);
              const accountId = itemAccountId(item);

              return (
                <article
                  key={item.uid}
                  className={cn(
                    "rounded-card border border-white/10 bg-white/[0.03] p-5 transition-all duration-300",
                    removingUid === item.uid &&
                      "translate-y-1 opacity-0",
                  )}
                >
                  <div className="flex items-start justify-between gap-3">
                    <div className="flex min-w-0 items-center gap-2.5">
                      <Avatar name={itemNama(item)} size="sm" />
                      <div className="min-w-0">
                        <p className="truncate text-xs font-bold text-ink">
                          {itemNama(item)}
                        </p>
                        <p className="mt-0.5 truncate text-[10px] text-ink-faint">
                          {itemEmail(item)}
                        </p>
                      </div>
                    </div>
                    <StatusBadge item={item} />
                  </div>

                  <div className="mt-2 flex flex-wrap items-center gap-1.5">
                    <CategoryBadge item={item} />
                    {item.kategori === "SIMAT" ? (
                      <Badge tone="slate" size="xs">
                        {item.link.isNewAccount
                          ? "Akun baru"
                          : "Akun lama"}
                      </Badge>
                    ) : null}
                  </div>

                  <dl className="mt-3 grid grid-cols-2 gap-2 rounded-input border border-white/10 bg-white/[0.03] p-2.5 text-[10px]">
                    {item.kategori === "LOKAL" ? (
                      <>
                        <div>
                          <dt className="font-bold uppercase tracking-[0.12em] text-ink-faint">
                            NIM Klaim
                          </dt>
                          <dd className="mt-0.5 font-semibold text-ink">
                            {item.registration.nimClaim ?? "—"}
                          </dd>
                        </div>
                        <div>
                          <dt className="font-bold uppercase tracking-[0.12em] text-ink-faint">
                            Prodi Klaim
                          </dt>
                          <dd className="mt-0.5 truncate font-semibold text-ink">
                            {item.registration.programStudiClaim ??
                              "Belum diisi"}
                          </dd>
                        </div>
                      </>
                    ) : (
                      <>
                        <div>
                          <dt className="font-bold uppercase tracking-[0.12em] text-ink-faint">
                            Identitas SIMAT
                          </dt>
                          <dd className="mt-0.5 font-semibold text-ink">
                            {item.link.providerUserId}
                          </dd>
                          <dd className="mt-0.5 truncate font-semibold text-ink">
                            {item.link.simatProgramStudi}
                          </dd>
                        </div>
                        <div>
                          <dt className="font-bold uppercase tracking-[0.12em] text-ink-faint">
                            Status Akademik
                          </dt>
                          <dd className="mt-0.5 font-semibold text-ink">
                            {item.link.simatStatusAkademik}
                          </dd>
                          <dd className="mt-0.5 text-ink-faint">
                            {item.link.simatEmail}
                          </dd>
                        </div>
                      </>
                    )}
                    <div>
                      <dt className="font-bold uppercase tracking-[0.12em] text-ink-faint">
                        Diajukan
                      </dt>
                      <dd className="mt-0.5 font-semibold text-ink">
                        {formatDate(itemCreatedAt(item))}
                      </dd>
                    </div>
                    <div>
                      <dt className="font-bold uppercase tracking-[0.12em] text-ink-faint">
                        Akun
                      </dt>
                      <dd className="mt-0.5 font-semibold text-ink">
                        {accountId ? `#${accountId}` : "Belum terpetakan"}
                      </dd>
                    </div>
                  </dl>

                  {item.kategori === "SIMAT" ? (
                    <div className="mt-2 rounded-input border border-white/10 bg-white/[0.03] p-2.5 text-[10px]">
                      <p className="font-bold uppercase tracking-[0.12em] text-ink-faint">
                        Akun Repository tujuan
                      </p>
                      {item.link.target ? (
                        <p className="mt-1 font-semibold text-ink">
                          {item.link.target.nama} (
                          {item.link.target.email}) ·{" "}
                          {ROLE_META[item.link.target.role].label} ·{" "}
                          {item.link.target.nim ??
                            item.link.target.claimNim ??
                            "Tanpa NIM"}
                        </p>
                      ) : (
                        <p className="mt-1 font-semibold text-rose-300/80">
                          Belum ada akun target
                        </p>
                      )}
                    </div>
                  ) : null}

                  {reason ? (
                    <Callout variant="danger" className="mt-2">
                      Alasan: {reason}
                    </Callout>
                  ) : null}

                  {item.status === "PENDING_VERIFICATION" ? (
                    <div className="mt-3 flex gap-2 border-t border-white/10 pt-3">
                      <Button
                        variant="mint"
                        size="sm"
                        icon={<CheckCircle2 />}
                        onClick={() => setApproveTarget(item)}
                        disabled={
                          item.kategori === "SIMAT" &&
                          !item.link.target
                        }
                        className="flex-1"
                      >
                        {item.kategori === "SIMAT" &&
                        item.link.isNewAccount
                          ? "Aktifkan & tautkan"
                          : "Setujui"}
                      </Button>
                      <Button
                        variant="ghost"
                        size="sm"
                        icon={<XCircle />}
                        onClick={() => setRejectTarget(item)}
                        className="flex-1 text-rose-300 hover:bg-rose-400/10 hover:text-rose-200"
                      >
                        Tolak
                      </Button>
                    </div>
                  ) : (
                    <p className="mt-3 flex items-center gap-1.5 border-t border-white/10 pt-3 text-[10px] font-semibold text-ink-faint">
                      <ShieldCheck
                        className="size-3.5"
                        aria-hidden="true"
                      />
                      Permintaan sudah diproses
                    </p>
                  )}
                </article>
              );
            })}
          </div>

          <div className="px-4 pb-4 sm:px-5">
            <Pagination
              total={total}
              page={page}
              pageSize={PAGE_SIZE}
              onPageChange={setPage}
              itemLabel="mahasiswa"
            />
          </div>
        </>
      )}

      {approveTarget?.kategori === "LOKAL" ? (
        <ApproveRegistrationModal
          target={approveTarget.registration}
          onClose={() => setApproveTarget(null)}
          onApproved={() => handleApproved(approveTarget)}
        />
      ) : null}
      {approveTarget?.kategori === "SIMAT" ? (
        <ApproveSimatLinkModal
          target={approveTarget.link}
          onClose={() => setApproveTarget(null)}
          onApproved={() => handleApproved(approveTarget)}
        />
      ) : null}
      {rejectTarget?.kategori === "LOKAL" ? (
        <RejectRegistrationModal
          target={rejectTarget.registration}
          onClose={() => setRejectTarget(null)}
          onRejected={() => handleRejected(rejectTarget)}
        />
      ) : null}
      {rejectTarget?.kategori === "SIMAT" ? (
        <RejectSimatLinkModal
          target={rejectTarget.link}
          onClose={() => setRejectTarget(null)}
          onRejected={() => handleRejected(rejectTarget)}
        />
      ) : null}
    </Card>
  );
}

function ApproveRegistrationModal({
  target,
  onClose,
  onApproved,
}: {
  target: RegistrationItem | null;
  onClose: () => void;
  onApproved: () => void;
}) {
  const toast = useToast();
  const [nim, setNim] = useState("");
  const [programStudi, setProgramStudi] = useState(PROGRAM_STUDI_DEFAULT);
  const [errors, setErrors] = useState<{ nim?: string; programStudi?: string }>(
    {},
  );
  const [error, setError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!target) return;
    setNim(target.nimClaim ?? "");
    setProgramStudi(target.programStudiClaim || PROGRAM_STUDI_DEFAULT);
    setErrors({});
    setError(null);
  }, [target]);

  const submit = async () => {
    if (!target || saving) return;

    const nextErrors: { nim?: string; programStudi?: string } = {};
    if (!nim.trim()) {
      nextErrors.nim = "NIM wajib diisi.";
    } else if (!/^\d{5,20}$/.test(nim.trim())) {
      nextErrors.nim = "NIM harus terdiri dari 5–20 digit angka.";
    }
    if (!programStudi.trim()) {
      nextErrors.programStudi = "Program studi wajib dipilih.";
    }

    setErrors(nextErrors);
    if (Object.keys(nextErrors).length > 0) return;

    setSaving(true);
    setError(null);
    try {
      await tendikService.approveRegistration(target.id, {
        nim: nim.trim(),
        programStudi: programStudi.trim(),
      });
      onApproved();
    } catch (err) {
      const message = getApiErrorMessage(
        err,
        "Pendaftaran gagal disetujui. Silakan coba lagi.",
      );
      setError(message);
      toast.error("Gagal menyetujui", message);
    } finally {
      setSaving(false);
    }
  };

  return (
    <Modal
      open={Boolean(target)}
      onClose={saving ? () => undefined : onClose}
      title="Setujui pendaftaran mahasiswa"
      description="Lengkapi data akademik sebelum akun diaktifkan."
      icon={<CheckCircle2 className="size-5" />}
      size="md"
      closeOnBackdrop={!saving}
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={saving}>
            Batal
          </Button>
          <Button
            variant="mint"
            onClick={() => void submit()}
            loading={saving}
            icon={<CheckCircle2 />}
          >
            Setujui pendaftaran
          </Button>
        </>
      }
    >
      {target ? (
        <div className="space-y-4">
          {error ? <Callout variant="danger">{error}</Callout> : null}

          <div className="flex items-center gap-3 rounded-input border border-white/10 bg-white/[0.04] p-3.5">
            <Avatar name={target.nama} size="md" />
            <div className="min-w-0">
              <p className="truncate text-sm font-bold text-ink">
                {target.nama}
              </p>
              <p className="mt-0.5 truncate text-xs text-ink-soft">
                {target.email}
              </p>
            </div>
          </div>

          <Callout variant="warning">
            Data di bawah akan menjadi NIM dan program studi resmi mahasiswa.
            Pastikan sudah sesuai dengan data akademik.
          </Callout>

          <Input
            label="NIM"
            placeholder="Contoh: 24520017"
            value={nim}
            onChange={(event) => {
              setNim(event.target.value);
              setErrors((current) => ({ ...current, nim: undefined }));
              setError(null);
            }}
            error={errors.nim}
            maxLength={20}
            inputMode="numeric"
            autoComplete="off"
            required
          />

          <div>
            <p className="mb-1.5 text-xs font-bold text-slate-200">
              Program studi <span className="text-coral-500">*</span>
            </p>
            <SelectMenu
              value={programStudi}
              options={prodiOptions(target.programStudiClaim)}
              onChange={(value) => {
                setProgramStudi(value);
                setErrors((current) => ({
                  ...current,
                  programStudi: undefined,
                }));
                setError(null);
              }}
              placeholder="Pilih program studi"
              className="w-full"
            />
            {errors.programStudi ? (
              <p
                className="mt-1 text-xs font-medium text-coral-600"
                role="alert"
              >
                {errors.programStudi}
              </p>
            ) : null}
          </div>
        </div>
      ) : null}
    </Modal>
  );
}

function RejectRegistrationModal({
  target,
  onClose,
  onRejected,
}: {
  target: RegistrationItem | null;
  onClose: () => void;
  onRejected: () => void;
}) {
  const toast = useToast();
  const [alasan, setAlasan] = useState("");
  const [error, setError] = useState<string | undefined>();
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!target) return;
    setAlasan("");
    setError(undefined);
  }, [target]);

  const submit = async () => {
    if (!target || saving) return;

    if (alasan.trim().length < 3) {
      setError("Alasan penolakan wajib diisi minimal 3 karakter.");
      return;
    }

    setSaving(true);
    setError(undefined);
    try {
      await tendikService.rejectRegistration(target.id, {
        alasan: alasan.trim(),
      });
      onRejected();
    } catch (err) {
      const message = getApiErrorMessage(
        err,
        "Pendaftaran gagal ditolak. Silakan coba lagi.",
      );
      setError(message);
      toast.error("Gagal menolak", message);
    } finally {
      setSaving(false);
    }
  };

  return (
    <Modal
      open={Boolean(target)}
      onClose={saving ? () => undefined : onClose}
      title="Tolak pendaftaran mahasiswa"
      description={
        target
          ? `Akun ${target.nama} tidak akan diaktifkan.`
          : "Pendaftaran tidak akan diaktifkan."
      }
      icon={<XCircle className="size-5" />}
      size="sm"
      closeOnBackdrop={!saving}
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={saving}>
            Batal
          </Button>
          <Button
            variant="danger"
            onClick={() => void submit()}
            loading={saving}
            icon={<XCircle />}
          >
            Tolak pendaftaran
          </Button>
        </>
      }
    >
      {target ? (
        <div className="space-y-4">
          <div className="flex items-center gap-3 rounded-input border border-white/10 bg-white/[0.04] p-3.5">
            <Avatar name={target.nama} size="md" />
            <div className="min-w-0">
              <p className="truncate text-sm font-bold text-ink">
                {target.nama}
              </p>
              <p className="mt-0.5 truncate text-xs text-ink-soft">
                {target.email}
              </p>
            </div>
          </div>

          <Textarea
            label="Alasan penolakan"
            placeholder="Jelaskan alasan agar mahasiswa dapat memperbaiki pendaftarannya…"
            value={alasan}
            onChange={(event) => {
              setAlasan(event.target.value);
              setError(undefined);
            }}
            error={error}
            maxLength={500}
            rows={4}
            required
            hint={`${alasan.trim().length}/500 karakter`}
          />
        </div>
      ) : null}
    </Modal>
  );
}

function IdentitySummary({ item }: { item: SimatLinkRequestItem }) {
  return (
    <div className="grid gap-2.5 sm:grid-cols-2">
      <div className="rounded-input border border-white/10 bg-white/[0.04] p-3.5">
        <p className="text-[10px] font-bold uppercase tracking-[0.14em] text-cyan-200/70">
          Identitas SIMAT terverifikasi
        </p>
        <div className="mt-2 flex items-center gap-2.5">
          <Avatar name={item.simatNama} size="sm" />
          <div className="min-w-0">
            <p className="truncate text-xs font-bold text-ink">
              {item.simatNama}
            </p>
            <p className="mt-0.5 truncate text-[11px] text-ink-soft">
              {item.providerUserId} · {item.simatEmail}
            </p>
          </div>
        </div>
        <p className="mt-2 text-[10px] text-ink-faint">
          {item.simatProgramStudi} · status {item.simatStatusAkademik}
        </p>
      </div>

      <div className="rounded-input border border-white/10 bg-white/[0.04] p-3.5">
        <p className="text-[10px] font-bold uppercase tracking-[0.14em] text-violet-200/70">
          Akun Repository tujuan
        </p>
        {item.target ? (
          <>
            <div className="mt-2 flex items-center gap-2.5">
              <Avatar name={item.target.nama} size="sm" />
              <div className="min-w-0">
                <p className="truncate text-xs font-bold text-ink">
                  {item.target.nama}
                </p>
                <p className="mt-0.5 truncate text-[11px] text-ink-soft">
                  {item.target.email}
                </p>
              </div>
            </div>
            <p className="mt-2 text-[10px] text-ink-faint">
              {ROLE_META[item.target.role].label} · status{" "}
              {item.target.status} ·{" "}
              {item.target.nim ?? item.target.claimNim ?? "Tanpa NIM"}
            </p>
          </>
        ) : (
          <div className="mt-2 flex items-center gap-2 text-[11px] text-ink-faint">
            <UserRound className="size-4" />
            Belum ada akun target
          </div>
        )}
      </div>
    </div>
  );
}

function ApproveSimatLinkModal({
  target,
  onClose,
  onApproved,
}: {
  target: SimatLinkRequestItem | null;
  onClose: () => void;
  onApproved: () => void;
}) {
  const toast = useToast();
  const [error, setError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!target) return;
    setError(null);
  }, [target]);

  const submit = async () => {
    if (!target || saving) return;

    setSaving(true);
    setError(null);
    try {
      await tendikService.approveSimatLink(target.id);
      onApproved();
    } catch (err) {
      const message = getApiErrorMessage(
        err,
        "Permintaan penautan gagal disetujui. Silakan coba lagi.",
      );
      setError(message);
      toast.error("Gagal menyetujui", message);
    } finally {
      setSaving(false);
    }
  };

  return (
    <Modal
      open={Boolean(target)}
      onClose={saving ? () => undefined : onClose}
      title={
        target?.isNewAccount
          ? "Aktifkan akun baru SIMAT"
          : "Setujui penautan identitas SIMAT"
      }
      description="Periksa kembali identitas SIMAT dan akun Repository tujuan."
      icon={<CheckCircle2 className="size-5" />}
      size="lg"
      closeOnBackdrop={!saving}
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={saving}>
            Batal
          </Button>
          <Button
            variant="mint"
            onClick={() => void submit()}
            loading={saving}
            icon={<CheckCircle2 />}
            disabled={!target?.target}
          >
            {target?.isNewAccount
              ? "Aktifkan & tautkan"
              : "Setujui penautan"}
          </Button>
        </>
      }
    >
      {target ? (
        <div className="space-y-4">
          {error ? <Callout variant="danger">{error}</Callout> : null}

          <IdentitySummary item={target} />

          <Callout variant="warning">
            {target.isNewAccount
              ? "Menyetujui akan mengaktifkan akun, membuat data mahasiswa dengan NIM dari SIMAT, lalu menautkan identitas SIMAT secara permanen."
              : "Menyetujui akan menautkan identitas SIMAT ke akun Repository yang sudah ada. Email login lokal, password lokal, dan data peminatan tidak diubah sehingga login lokal tetap berfungsi."}
          </Callout>

          <p className="text-[11px] leading-relaxed text-ink-faint">
            Password dan token SIMAT tidak pernah disimpan oleh Repository.
            Penolakan akan menyimpan alasan dan dapat ditampilkan kepada
            mahasiswa saat mencoba login kembali.
          </p>
        </div>
      ) : null}
    </Modal>
  );
}

function RejectSimatLinkModal({
  target,
  onClose,
  onRejected,
}: {
  target: SimatLinkRequestItem | null;
  onClose: () => void;
  onRejected: () => void;
}) {
  const toast = useToast();
  const [alasan, setAlasan] = useState("");
  const [error, setError] = useState<string | undefined>();
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!target) return;
    setAlasan("");
    setError(undefined);
  }, [target]);

  const submit = async () => {
    if (!target || saving) return;

    if (alasan.trim().length < 3) {
      setError("Alasan penolakan wajib diisi minimal 3 karakter.");
      return;
    }

    setSaving(true);
    setError(undefined);
    try {
      await tendikService.rejectSimatLink(target.id, {
        alasan: alasan.trim(),
      });
      onRejected();
    } catch (err) {
      const message = getApiErrorMessage(
        err,
        "Permintaan penautan gagal ditolak. Silakan coba lagi.",
      );
      setError(message);
      toast.error("Gagal menolak", message);
    } finally {
      setSaving(false);
    }
  };

  return (
    <Modal
      open={Boolean(target)}
      onClose={saving ? () => undefined : onClose}
      title="Tolak permintaan penautan SIMAT"
      description={
        target
          ? `${target.simatNama} (${target.providerUserId}) tidak akan ditautkan.`
          : "Permintaan penautan tidak akan disetujui."
      }
      icon={<XCircle className="size-5" />}
      size="sm"
      closeOnBackdrop={!saving}
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={saving}>
            Batal
          </Button>
          <Button
            variant="danger"
            onClick={() => void submit()}
            loading={saving}
            icon={<XCircle />}
          >
            Tolak permintaan
          </Button>
        </>
      }
    >
      {target ? (
        <div className="space-y-4">
          <div className="rounded-input border border-white/10 bg-white/[0.04] p-3.5">
            <div className="flex items-center gap-2.5">
              <Avatar name={target.simatNama} size="sm" />
              <div className="min-w-0">
                <p className="truncate text-xs font-bold text-ink">
                  {target.simatNama}
                </p>
                <p className="mt-0.5 truncate text-[11px] text-ink-soft">
                  {target.providerUserId} · {target.simatEmail}
                </p>
              </div>
            </div>
          </div>

          {target.isNewAccount ? (
            <Callout variant="warning">
              Akun baru yang terkait permintaan ini akan ikut ditolak dan tidak
              dapat digunakan sampai diperbaiki.
            </Callout>
          ) : null}

          <Textarea
            label="Alasan penolakan"
            placeholder="Jelaskan alasan agar mahasiswa dapat menindaklanjuti ke Tendik…"
            value={alasan}
            onChange={(event) => {
              setAlasan(event.target.value);
              setError(undefined);
            }}
            error={error}
            maxLength={500}
            rows={4}
            required
            hint={`${alasan.trim().length}/500 karakter`}
          />
        </div>
      ) : null}
    </Modal>
  );
}
