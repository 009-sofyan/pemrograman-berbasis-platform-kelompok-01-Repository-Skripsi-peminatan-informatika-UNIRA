import type { NextFunction, Response } from "express";
import {
  and,
  count,
  desc,
  eq,
  inArray,
  like,
  or,
  sql,
  type SQL,
} from "drizzle-orm";

import { db } from "../db/index.js";
import { mahasiswa } from "../db/mahasiswa.js";
import { simatLinkRequests } from "../db/simatLinkRequests.js";
import { users, type UserAccountStatus } from "../db/users.js";
import type { AuthRequest } from "../middlewares/authMiddleware.js";
import { SIMAT_PROVIDER } from "../services/simatLinkService.js";
import { getValidatedQuery } from "../validation/validate.js";
import type { TendikVerificationQueueQuery } from "../validation/schemas.js";

type VerificationQueueCategory = "SEMUA" | "LOKAL" | "SIMAT";

const EMPTY_COUNTS: Record<UserAccountStatus, number> = {
  ACTIVE: 0,
  PENDING_VERIFICATION: 0,
  REJECTED: 0,
};

/**
 * Akun yang dibuat otomatis oleh login SIMAT (bukan pendaftaran manual)
 * memiliki baris permintaan penautan dengan `is_new_account = 1`. Akun
 * tersebut hanya ditampilkan pada kategori SIMAT UNIRA.
 */
const LOCAL_EXCLUDES_NEW_SIMAT_ACCOUNT = sql`NOT EXISTS (
  SELECT 1 FROM simat_link_requests slr
  WHERE slr.provider = ${SIMAT_PROVIDER}
    AND slr.target_user_id = ${users.id}
    AND slr.is_new_account = 1
)`;

/**
 * Pada kategori Semua, mahasiswa yang sudah memiliki permintaan penautan
 * SIMAT hanya ditampilkan sebagai item SIMAT UNIRA agar tidak muncul dua kali.
 */
const LOCAL_EXCLUDES_ANY_SIMAT_REQUEST = sql`NOT EXISTS (
  SELECT 1 FROM simat_link_requests slr
  WHERE slr.provider = ${SIMAT_PROVIDER}
    AND slr.target_user_id = ${users.id}
)`;

function mapSimatStatusToAccount(
  status: "PENDING" | "APPROVED" | "REJECTED"
): UserAccountStatus {
  switch (status) {
    case "PENDING":
      return "PENDING_VERIFICATION";
    case "APPROVED":
      return "ACTIVE";
    case "REJECTED":
      return "REJECTED";
  }
}

function mapAccountStatusToSimat(
  status: UserAccountStatus
): "PENDING" | "APPROVED" | "REJECTED" {
  switch (status) {
    case "PENDING_VERIFICATION":
      return "PENDING";
    case "ACTIVE":
      return "APPROVED";
    case "REJECTED":
      return "REJECTED";
  }
}

function buildLocalFilter(
  query: TendikVerificationQueueQuery,
  excludeCondition: SQL
): SQL {
  const conditions: SQL[] = [excludeCondition];

  if (query.status) {
    conditions.push(eq(users.status, query.status));
  }

  if (query.q?.trim()) {
    const keyword = `%${query.q.trim()}%`;
    const searchCondition = or(
      like(users.nama, keyword),
      like(users.email, keyword),
      like(users.claimNim, keyword)
    );

    if (searchCondition) {
      conditions.push(searchCondition);
    }
  }

  return and(eq(users.role, "mahasiswa"), ...conditions) as SQL;
}

function buildSimatFilter(query: TendikVerificationQueueQuery): SQL {
  const conditions: SQL[] = [eq(simatLinkRequests.provider, SIMAT_PROVIDER)];

  if (query.status) {
    conditions.push(
      eq(simatLinkRequests.status, mapAccountStatusToSimat(query.status))
    );
  }

  if (query.q?.trim()) {
    const keyword = `%${query.q.trim()}%`;
    const searchCondition = or(
      like(simatLinkRequests.simatNama, keyword),
      like(simatLinkRequests.simatEmail, keyword),
      like(simatLinkRequests.providerUserId, keyword)
    );

    if (searchCondition) {
      conditions.push(searchCondition);
    }
  }

  return and(...conditions) as SQL;
}

function timestampOf(value: Date | string | null | undefined): number {
  if (!value) return 0;
  const parsed = new Date(value).getTime();
  return Number.isFinite(parsed) ? parsed : 0;
}

export async function getVerificationQueue(
  req: AuthRequest,
  res: Response,
  next: NextFunction
) {
  try {
    const query = getValidatedQuery<TendikVerificationQueueQuery>(res);
    const kategori: VerificationQueueCategory = query.kategori ?? "SEMUA";
    const page = query.page ?? 1;
    const limit = query.limit ?? 10;
    const includeLocal = kategori !== "SIMAT";
    const includeSimat = kategori !== "LOKAL";

    const localExcludeCondition =
      kategori === "LOKAL"
        ? LOCAL_EXCLUDES_NEW_SIMAT_ACCOUNT
        : LOCAL_EXCLUDES_ANY_SIMAT_REQUEST;
    const localWhere = buildLocalFilter(query, localExcludeCondition);
    const simatWhere = buildSimatFilter(query);

    const [
      localCountRows,
      localDedupCountRows,
      simatCountRows,
      localTotalRows,
      simatTotalRows,
    ] = await Promise.all([
      db
        .select({ status: users.status, total: count() })
        .from(users)
        .where(
          and(
            eq(users.role, "mahasiswa"),
            LOCAL_EXCLUDES_NEW_SIMAT_ACCOUNT
          )
        )
        .groupBy(users.status),
      db
        .select({ status: users.status, total: count() })
        .from(users)
        .where(
          and(
            eq(users.role, "mahasiswa"),
            LOCAL_EXCLUDES_ANY_SIMAT_REQUEST
          )
        )
        .groupBy(users.status),
      db
        .select({ status: simatLinkRequests.status, total: count() })
        .from(simatLinkRequests)
        .where(eq(simatLinkRequests.provider, SIMAT_PROVIDER))
        .groupBy(simatLinkRequests.status),
      includeLocal
        ? db.select({ total: count() }).from(users).where(localWhere)
        : Promise.resolve([{ total: 0 }]),
      includeSimat
        ? db
            .select({ total: count() })
            .from(simatLinkRequests)
            .where(simatWhere)
        : Promise.resolve([{ total: 0 }]),
    ]);

    const localCounts = { ...EMPTY_COUNTS };
    for (const row of localCountRows) {
      if (row.status in localCounts) {
        localCounts[row.status] = Number(row.total);
      }
    }

    const localDedupCounts = { ...EMPTY_COUNTS };
    for (const row of localDedupCountRows) {
      if (row.status in localDedupCounts) {
        localDedupCounts[row.status] = Number(row.total);
      }
    }

    const simatCounts = { ...EMPTY_COUNTS };
    for (const row of simatCountRows) {
      const normalized = mapSimatStatusToAccount(row.status);
      simatCounts[normalized] += Number(row.total);
    }

    const counts = { ...EMPTY_COUNTS };
    for (const status of Object.keys(counts) as UserAccountStatus[]) {
      if (kategori === "LOKAL") {
        counts[status] = localCounts[status];
      } else if (kategori === "SIMAT") {
        counts[status] = simatCounts[status];
      } else {
        counts[status] = localDedupCounts[status] + simatCounts[status];
      }
    }

    const pendingByCategory: Record<VerificationQueueCategory, number> = {
      SEMUA:
        localDedupCounts.PENDING_VERIFICATION +
        simatCounts.PENDING_VERIFICATION,
      LOKAL: localCounts.PENDING_VERIFICATION,
      SIMAT: simatCounts.PENDING_VERIFICATION,
    };

    const total =
      Number(localTotalRows[0]?.total ?? 0) +
      Number(simatTotalRows[0]?.total ?? 0);
    const offset = (page - 1) * limit;
    const fetchWindow = offset + limit;

    let data: Array<Record<string, unknown>> = [];

    if (offset < total) {
      const [localRows, simatRows] = await Promise.all([
        includeLocal
          ? db
              .select({
                id: users.id,
                nama: users.nama,
                email: users.email,
                nimClaim: users.claimNim,
                programStudiClaim: users.claimProgramStudi,
                createdAt: users.createdAt,
                status: users.status,
                verifiedAt: users.verifiedAt,
                rejectReason: users.rejectReason,
              })
              .from(users)
              .where(localWhere)
              .orderBy(desc(users.createdAt), desc(users.id))
              .limit(fetchWindow)
          : Promise.resolve([]),
        includeSimat
          ? db
              .select({
                id: simatLinkRequests.id,
                provider: simatLinkRequests.provider,
                providerUserId: simatLinkRequests.providerUserId,
                simatNama: simatLinkRequests.simatNama,
                simatEmail: simatLinkRequests.simatEmail,
                simatProgramStudi: simatLinkRequests.simatProgramStudi,
                simatStatusAkademik:
                  simatLinkRequests.simatStatusAkademik,
                targetUserId: simatLinkRequests.targetUserId,
                isNewAccount: simatLinkRequests.isNewAccount,
                status: simatLinkRequests.status,
                requestedAt: simatLinkRequests.requestedAt,
                reviewedAt: simatLinkRequests.reviewedAt,
                rejectReason: simatLinkRequests.rejectReason,
              })
              .from(simatLinkRequests)
              .where(simatWhere)
              .orderBy(
                desc(simatLinkRequests.requestedAt),
                desc(simatLinkRequests.id)
              )
              .limit(fetchWindow)
          : Promise.resolve([]),
      ]);

      const targetIds = Array.from(
        new Set(
          simatRows
            .map((row) => row.targetUserId)
            .filter((id): id is number => typeof id === "number")
        )
      );

      const targetRows =
        targetIds.length > 0
          ? await db
              .select({
                id: users.id,
                nama: users.nama,
                email: users.email,
                role: users.role,
                status: users.status,
                claimNim: users.claimNim,
                nim: mahasiswa.nim,
              })
              .from(users)
              .leftJoin(mahasiswa, eq(mahasiswa.userId, users.id))
              .where(inArray(users.id, targetIds))
          : [];

      const targetById = new Map(
        targetRows.map((row) => [row.id, row])
      );

      const merged: Array<{
        sortTime: number;
        sortId: number;
        item: Record<string, unknown>;
      }> = [
        ...localRows.map((row) => ({
          sortTime: timestampOf(row.createdAt),
          sortId: row.id,
          item: {
            uid: `lokal:${row.id}`,
            kategori: "LOKAL",
            status: row.status,
            registration: row,
          },
        })),
        ...simatRows.map((row) => {
          const normalizedStatus = mapSimatStatusToAccount(row.status);
          const target = row.targetUserId
            ? targetById.get(row.targetUserId) ?? null
            : null;

          return {
            sortTime: timestampOf(row.requestedAt),
            sortId: row.id,
            item: {
              uid: `simat:${row.id}`,
              kategori: "SIMAT",
              status: normalizedStatus,
              link: {
                ...row,
                target,
              },
            },
          };
        }),
      ];

      merged.sort((left, right) => {
        if (right.sortTime !== left.sortTime) {
          return right.sortTime - left.sortTime;
        }
        if (right.sortId !== left.sortId) {
          return right.sortId - left.sortId;
        }
        return String(left.item.uid).localeCompare(
          String(right.item.uid)
        );
      });

      data = merged
        .slice(offset, offset + limit)
        .map((entry) => entry.item);
    }

    return res.status(200).json({
      message: "Antrean verifikasi mahasiswa berhasil diambil",
      kategori,
      data,
      total,
      page,
      limit,
      counts,
      pendingByCategory,
    });
  } catch (error) {
    next(error);
  }
}
