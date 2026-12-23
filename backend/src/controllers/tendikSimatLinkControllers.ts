import type { NextFunction, Response } from "express";
import { and, count, desc, eq, inArray, like, or } from "drizzle-orm";

import { db } from "../db/index.js";
import { mahasiswa } from "../db/mahasiswa.js";
import {
  simatLinkRequests,
  type SimatLinkRequestStatus,
} from "../db/simatLinkRequests.js";
import { users } from "../db/users.js";
import { AppError } from "../errors/AppError.js";
import type { AuthRequest } from "../middlewares/authMiddleware.js";
import {
  assertSimatEmailAvailable,
  createSimatProviderLink,
  SIMAT_PROVIDER,
} from "../services/simatLinkService.js";
import { getValidatedQuery } from "../validation/validate.js";
import type { TendikSimatLinkQuery } from "../validation/schemas.js";

const EMPTY_COUNTS: Record<SimatLinkRequestStatus, number> = {
  PENDING: 0,
  APPROVED: 0,
  REJECTED: 0,
};

function isDuplicateEntry(error: unknown): boolean {
  return (
    typeof error === "object" &&
    error !== null &&
    (error as { code?: unknown }).code === "ER_DUP_ENTRY"
  );
}

function parseId(value: string | string[] | undefined): number {
  if (typeof value !== "string") {
    throw new AppError(400, "ID permintaan tautan tidak valid");
  }

  const id = Number(value);

  if (!Number.isInteger(id) || id <= 0) {
    throw new AppError(400, "ID permintaan tautan tidak valid");
  }

  return id;
}

async function getStatusCounts(): Promise<Record<SimatLinkRequestStatus, number>> {
  const rows = await db
    .select({
      status: simatLinkRequests.status,
      total: count(),
    })
    .from(simatLinkRequests)
    .groupBy(simatLinkRequests.status);

  const counts = { ...EMPTY_COUNTS };

  for (const row of rows) {
    if (row.status in counts) {
      counts[row.status] = Number(row.total);
    }
  }

  return counts;
}

export async function getSimatLinkRequests(
  req: AuthRequest,
  res: Response,
  next: NextFunction
) {
  try {
    const query = getValidatedQuery<TendikSimatLinkQuery>(res);
    const page = query.page ?? 1;
    const limit = query.limit ?? 10;
    const conditions = [];

    if (query.status) {
      conditions.push(eq(simatLinkRequests.status, query.status));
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

    const where = conditions.length > 0 ? and(...conditions) : undefined;

    const [rows, totalRows, counts] = await Promise.all([
      db
        .select({
          id: simatLinkRequests.id,
          provider: simatLinkRequests.provider,
          providerUserId: simatLinkRequests.providerUserId,
          simatNama: simatLinkRequests.simatNama,
          simatEmail: simatLinkRequests.simatEmail,
          simatProgramStudi: simatLinkRequests.simatProgramStudi,
          simatStatusAkademik: simatLinkRequests.simatStatusAkademik,
          targetUserId: simatLinkRequests.targetUserId,
          isNewAccount: simatLinkRequests.isNewAccount,
          status: simatLinkRequests.status,
          requestedAt: simatLinkRequests.requestedAt,
          reviewedAt: simatLinkRequests.reviewedAt,
          rejectReason: simatLinkRequests.rejectReason,
        })
        .from(simatLinkRequests)
        .where(where)
        .orderBy(desc(simatLinkRequests.requestedAt), desc(simatLinkRequests.id))
        .limit(limit)
        .offset((page - 1) * limit),
      db
        .select({ total: count() })
        .from(simatLinkRequests)
        .where(where),
      getStatusCounts(),
    ]);

    const targetIds = Array.from(
      new Set(
        rows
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

    const targetById = new Map(targetRows.map((row) => [row.id, row]));

    const data = rows.map((row) => {
      const target = row.targetUserId
        ? targetById.get(row.targetUserId) ?? null
        : null;

      return {
        ...row,
        target: target
          ? {
              id: target.id,
              nama: target.nama,
              email: target.email,
              role: target.role,
              status: target.status,
              claimNim: target.claimNim,
              nim: target.nim,
            }
          : null,
      };
    });

    return res.status(200).json({
      message: "Daftar permintaan penautan SIMAT berhasil diambil",
      data,
      total: Number(totalRows[0]?.total ?? 0),
      page,
      limit,
      counts,
    });
  } catch (error) {
    next(error);
  }
}

export async function approveSimatLinkRequest(
  req: AuthRequest,
  res: Response,
  next: NextFunction
) {
  try {
    const id = parseId(req.params.id);
    const actorId = req.user?.id;

    if (!actorId) {
      throw new AppError(401, "Autentikasi diperlukan");
    }

    let approved: {
      id: number;
      userId: number;
      nama: string;
      email: string;
      nim: string;
      programStudi: string;
      isNewAccount: boolean;
    };

    try {
      approved = await db.transaction(async (tx) => {
        const [request] = await tx
          .select({
            id: simatLinkRequests.id,
            provider: simatLinkRequests.provider,
            providerUserId: simatLinkRequests.providerUserId,
            simatEmail: simatLinkRequests.simatEmail,
            simatProgramStudi: simatLinkRequests.simatProgramStudi,
            targetUserId: simatLinkRequests.targetUserId,
            isNewAccount: simatLinkRequests.isNewAccount,
            status: simatLinkRequests.status,
          })
          .from(simatLinkRequests)
          .where(eq(simatLinkRequests.id, id))
          .limit(1)
          .for("update");

        if (!request || request.provider !== SIMAT_PROVIDER) {
          throw new AppError(404, "Permintaan tautan tidak ditemukan");
        }

        if (request.status !== "PENDING") {
          throw new AppError(
            409,
            "Permintaan tautan ini sudah diproses sebelumnya"
          );
        }

        if (!request.targetUserId) {
          throw new AppError(
            409,
            "Akun target permintaan tautan belum ditentukan"
          );
        }

        const [target] = await tx
          .select({
            id: users.id,
            nama: users.nama,
            email: users.email,
            role: users.role,
            status: users.status,
          })
          .from(users)
          .where(eq(users.id, request.targetUserId))
          .limit(1)
          .for("update");

        if (!target) {
          throw new AppError(404, "Akun target tidak ditemukan");
        }

        if (target.role !== "mahasiswa") {
          throw new AppError(
            409,
            "Hanya akun mahasiswa yang dapat ditautkan ke SIMAT"
          );
        }

        await assertSimatEmailAvailable(tx, request.simatEmail, target.id);

        const nim = request.providerUserId;
        let programStudi = request.simatProgramStudi;

        if (request.isNewAccount) {
          if (target.status !== "PENDING_VERIFICATION") {
            throw new AppError(
              409,
              "Pendaftaran akun ini sudah diproses sebelumnya"
            );
          }

          const [existingMahasiswa] = await tx
            .select({ id: mahasiswa.id })
            .from(mahasiswa)
            .where(eq(mahasiswa.userId, target.id))
            .limit(1);

          if (existingMahasiswa) {
            throw new AppError(
              409,
              "Akun ini sudah memiliki data mahasiswa"
            );
          }

          const [nimOwner] = await tx
            .select({ id: mahasiswa.id })
            .from(mahasiswa)
            .where(eq(mahasiswa.nim, nim))
            .limit(1);

          if (nimOwner) {
            throw new AppError(409, "NIM sudah terdaftar");
          }

          await tx.insert(mahasiswa).values({
            userId: target.id,
            nim,
            programStudi,
            peminatan: null,
          });

          await tx
            .update(users)
            .set({
              status: "ACTIVE",
              verifiedBy: actorId,
              verifiedAt: new Date(),
              rejectReason: null,
              claimNim: nim,
              claimProgramStudi: programStudi,
            })
            .where(eq(users.id, target.id));
        } else {
          if (target.status !== "ACTIVE") {
            throw new AppError(
              409,
              "Akun target belum aktif atau sudah ditolak"
            );
          }

          const [targetMahasiswa] = await tx
            .select({
              id: mahasiswa.id,
              nim: mahasiswa.nim,
              programStudi: mahasiswa.programStudi,
            })
            .from(mahasiswa)
            .where(eq(mahasiswa.userId, target.id))
            .limit(1);

          if (!targetMahasiswa) {
            throw new AppError(
              409,
              "Akun target belum memiliki data mahasiswa"
            );
          }

          if (targetMahasiswa.nim !== nim) {
            throw new AppError(
              409,
              "NIM akun tidak sesuai dengan identitas SIMAT yang terverifikasi"
            );
          }

          programStudi = targetMahasiswa.programStudi;
        }

        await createSimatProviderLink(tx, {
          userId: target.id,
          actorId,
          nim,
          requestId: request.id,
        });

        return {
          id: request.id,
          userId: target.id,
          nama: target.nama,
          email: target.email,
          nim,
          programStudi,
          isNewAccount: request.isNewAccount,
        };
      });
    } catch (error) {
      if (isDuplicateEntry(error)) {
        throw new AppError(
          409,
          "NIM sudah terdaftar atau identitas SIMAT sudah tertaut ke akun lain"
        );
      }

      throw error;
    }

    return res.status(200).json({
      message: approved.isNewAccount
        ? "Permintaan tautan SIMAT disetujui dan akun mahasiswa diaktifkan"
        : "Permintaan tautan SIMAT disetujui",
      data: approved,
    });
  } catch (error) {
    next(error);
  }
}

export async function rejectSimatLinkRequest(
  req: AuthRequest,
  res: Response,
  next: NextFunction
) {
  try {
    const id = parseId(req.params.id);
    const actorId = req.user?.id;

    if (!actorId) {
      throw new AppError(401, "Autentikasi diperlukan");
    }

    const { alasan } = req.body as { alasan: string };

    await db.transaction(async (tx) => {
      const [request] = await tx
        .select({
          id: simatLinkRequests.id,
          provider: simatLinkRequests.provider,
          targetUserId: simatLinkRequests.targetUserId,
          isNewAccount: simatLinkRequests.isNewAccount,
          status: simatLinkRequests.status,
        })
        .from(simatLinkRequests)
        .where(eq(simatLinkRequests.id, id))
        .limit(1)
        .for("update");

      if (!request || request.provider !== SIMAT_PROVIDER) {
        throw new AppError(404, "Permintaan tautan tidak ditemukan");
      }

      if (request.status !== "PENDING") {
        throw new AppError(
          409,
          "Permintaan tautan ini sudah diproses sebelumnya"
        );
      }

      const now = new Date();

      await tx
        .update(simatLinkRequests)
        .set({
          status: "REJECTED",
          rejectReason: alasan,
          reviewedBy: actorId,
          reviewedAt: now,
        })
        .where(eq(simatLinkRequests.id, request.id));

      // Akun baru yang lahir dari SIMAT ikut ditolak agar tidak tertinggal di
      // antrean registrasi. Akun lama tidak diubah statusnya.
      if (request.isNewAccount && request.targetUserId) {
        await tx
          .update(users)
          .set({
            status: "REJECTED",
            rejectReason: alasan,
            verifiedBy: actorId,
            verifiedAt: now,
          })
          .where(
            and(
              eq(users.id, request.targetUserId),
              eq(users.role, "mahasiswa"),
              eq(users.status, "PENDING_VERIFICATION")
            )
          );
      }
    });

    return res.status(200).json({
      message: "Permintaan tautan SIMAT ditolak",
    });
  } catch (error) {
    next(error);
  }
}
