
import type { NextFunction, Response } from "express";
import { db } from "../db/index.js";
import { users } from "../db/users.js";
import { mahasiswa } from "../db/mahasiswa.js";
import { simatLinkRequests } from "../db/simatLinkRequests.js";
import { userAuthProviders } from "../db/userAuthProviders.js";
import type { AuthRequest } from "../middlewares/authMiddleware.js";
import { and, desc, eq } from "drizzle-orm";
import {
  resolveSimatPhotoUrl,
  type AvatarSource,
} from "../services/profileService.js";
import { SIMAT_PROVIDER } from "../services/simatLinkService.js";
import { toPublicAvatarUrl } from "../utils/uploads.js";
import type {
  CreateMahasiswaInput,
  UpdateMahasiswaInput,
} from "../validation/schemas.js";

const MAHASISWA_DISPLAY_SELECTION = {
  id: mahasiswa.id,
  userId: users.id,
  localNama: users.nama,
  localEmail: users.email,
  localAvatarUrl: users.avatarUrl,
  localNim: mahasiswa.nim,
  localProgramStudi: mahasiswa.programStudi,
  peminatan: mahasiswa.peminatan,
  simatProviderId: userAuthProviders.id,
  simatProviderUserId: userAuthProviders.providerUserId,
  simatNama: simatLinkRequests.simatNama,
  simatEmail: simatLinkRequests.simatEmail,
  simatProgramStudi: simatLinkRequests.simatProgramStudi,
  simatStatusAkademik: simatLinkRequests.simatStatusAkademik,
  simatThumbnail: simatLinkRequests.simatThumbnail,
  simatSnapshotProviderUserId: simatLinkRequests.providerUserId,
  simatSnapshotTargetUserId: simatLinkRequests.targetUserId,
  simatSnapshotStatus: simatLinkRequests.status,
} as const;

interface MahasiswaDisplayRow {
  id: number;
  userId: number;
  localNama: string;
  localEmail: string;
  localAvatarUrl: string | null;
  localNim: string;
  localProgramStudi: string;
  peminatan: string | null;
  simatProviderId: number | null;
  simatProviderUserId: string | null;
  simatNama: string | null;
  simatEmail: string | null;
  simatProgramStudi: string | null;
  simatStatusAkademik: string | null;
  simatThumbnail: string | null;
  simatSnapshotProviderUserId: string | null;
  simatSnapshotTargetUserId: number | null;
  simatSnapshotStatus: "PENDING" | "APPROVED" | "REJECTED" | null;
}

/**
 * Memisahkan identitas tampilan dari data akun lokal.
 *
 * Identitas tampilan hanya memakai snapshot SIMAT yang berstatus APPROVED dan
 * benar-benar cocok dengan tautan `user_auth_providers` milik akun. Data lokal
 * tetap dikirim terpisah untuk formulir edit dan autentikasi.
 */
function composeMahasiswaResponse(row: MahasiswaDisplayRow) {
  const simatLinked = row.simatProviderId !== null;
  const hasVerifiedSnapshot =
    simatLinked &&
    row.simatSnapshotStatus === "APPROVED" &&
    row.simatProviderUserId !== null &&
    row.simatSnapshotProviderUserId === row.simatProviderUserId &&
    row.simatSnapshotTargetUserId === row.userId &&
    row.simatNama !== null &&
    row.simatEmail !== null &&
    row.simatProgramStudi !== null &&
    row.simatStatusAkademik !== null;

  const localAvatarUrl = toPublicAvatarUrl(row.localAvatarUrl);
  const simatPhotoUrl = hasVerifiedSnapshot
    ? resolveSimatPhotoUrl(row.userId, row.simatThumbnail)
    : null;
  const avatarUrl = simatPhotoUrl ?? localAvatarUrl;
  const avatarSource: AvatarSource | null = simatPhotoUrl
    ? "simat"
    : localAvatarUrl
      ? "local"
      : null;

  return {
    id: row.id,
    userId: row.userId,
    nama: hasVerifiedSnapshot ? row.simatNama! : row.localNama,
    email: hasVerifiedSnapshot ? row.simatEmail! : row.localEmail,
    nim: hasVerifiedSnapshot ? row.simatSnapshotProviderUserId! : row.localNim,
    programStudi: hasVerifiedSnapshot
      ? row.simatProgramStudi!
      : row.localProgramStudi,
    statusAkademik: hasVerifiedSnapshot ? row.simatStatusAkademik! : null,
    peminatan: row.peminatan,
    simatLinked,
    identitySource: hasVerifiedSnapshot ? ("simat" as const) : ("local" as const),
    localNama: row.localNama,
    localEmail: row.localEmail,
    localNim: row.localNim,
    localProgramStudi: row.localProgramStudi,
    localAvatarUrl,
    avatarUrl,
    avatarSource,
    simatPhotoUrl,
  };
}


export const createMahasiswa = async (
  req: AuthRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    if (req.user?.role !== "tendik") {
      return res.status(403).json({
        message: "Hanya tendik yang dapat menambahkan data mahasiswa",
      });
    }

    // Body sudah divalidasi dan dinormalisasi oleh createMahasiswaSchema.
    const { email, nim, programStudi } = req.body as CreateMahasiswaInput;

    const emailNormalized = email;
    const nimNormalized = nim;

    const [existingUser] = await db
      .select()
      .from(users)
      .where(eq(users.email, emailNormalized))
      .limit(1);

    if (!existingUser) {
      return res.status(404).json({
        message: "Akun mahasiswa belum terdaftar. Mahasiswa harus register terlebih dahulu",
      });
    }

    if (existingUser.role !== "mahasiswa") {
      return res.status(400).json({
        message: "Email tersebut bukan akun mahasiswa",
      });
    }

    const [existingData] = await db
      .select()
      .from(mahasiswa)
      .where(eq(mahasiswa.userId, existingUser.id))
      .limit(1);

    if (existingData) {
      return res.status(409).json({
        message: "Akun ini sudah memiliki data mahasiswa",
      });
    }

    const [existingNim] = await db
      .select()
      .from(mahasiswa)
      .where(eq(mahasiswa.nim, nimNormalized))
      .limit(1);

    if (existingNim) {
      return res.status(409).json({
        message: "NIM sudah terdaftar",
      });
    }

    await db.insert(mahasiswa).values({
      userId: existingUser.id,
      nim: nimNormalized,
      programStudi,
      peminatan: null,
    });

    return res.status(201).json({
      message: "Data mahasiswa berhasil ditambahkan",
      data: {
        userId: existingUser.id,
        nama: existingUser.nama,
        email: existingUser.email,
        nim: nimNormalized,
        programStudi,
        peminatan: null,
      },
    });
  } catch (error) {
    next(error);
  }
};



export const getMahasiswa = async (
  req: AuthRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    if (req.user?.role !== "tendik") {
      return res.status(403).json({
        message: "Hanya tendik yang dapat melihat daftar mahasiswa",
      });
    }

    const rows = await db
      .select(MAHASISWA_DISPLAY_SELECTION)
      .from(mahasiswa)
      .innerJoin(users, eq(mahasiswa.userId, users.id))
      .leftJoin(
        userAuthProviders,
        and(
          eq(userAuthProviders.userId, users.id),
          eq(userAuthProviders.provider, SIMAT_PROVIDER)
        )
      )
      .leftJoin(
        simatLinkRequests,
        and(
          eq(simatLinkRequests.provider, SIMAT_PROVIDER),
          eq(simatLinkRequests.status, "APPROVED"),
          eq(
            simatLinkRequests.providerUserId,
            userAuthProviders.providerUserId
          ),
          eq(simatLinkRequests.targetUserId, users.id)
        )
      )
      .orderBy(desc(mahasiswa.id));

    const data = rows.map((row) => composeMahasiswaResponse(row));

    return res.status(200).json({
      message: "Daftar mahasiswa berhasil diambil",
      total: data.length,
      data,
    });
  } catch (error) {
    next(error);
  }
};


export const getMahasiswaById = async (
  req: AuthRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    if (req.user?.role !== "tendik") {
      return res.status(403).json({
        message: "Hanya tendik yang dapat melihat detail mahasiswa",
      });
    }

    const id = Number(req.params.id);

    if (!Number.isInteger(id) || id <= 0) {
      return res.status(400).json({
        message: "ID mahasiswa tidak valid",
      });
    }

    const [row] = await db
      .select(MAHASISWA_DISPLAY_SELECTION)
      .from(mahasiswa)
      .innerJoin(users, eq(mahasiswa.userId, users.id))
      .leftJoin(
        userAuthProviders,
        and(
          eq(userAuthProviders.userId, users.id),
          eq(userAuthProviders.provider, SIMAT_PROVIDER)
        )
      )
      .leftJoin(
        simatLinkRequests,
        and(
          eq(simatLinkRequests.provider, SIMAT_PROVIDER),
          eq(simatLinkRequests.status, "APPROVED"),
          eq(
            simatLinkRequests.providerUserId,
            userAuthProviders.providerUserId
          ),
          eq(simatLinkRequests.targetUserId, users.id)
        )
      )
      .where(eq(mahasiswa.id, id))
      .limit(1);

    if (!row) {
      return res.status(404).json({
        message: "Mahasiswa tidak ditemukan",
      });
    }

    const data = composeMahasiswaResponse(row);

    return res.status(200).json({
      message: "Detail mahasiswa berhasil diambil",
      data,
    });
  } catch (error) {
    next(error);
  }
};


export const updateMahasiswa = async (
  req: AuthRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    if (req.user?.role !== "tendik") {
      return res.status(403).json({
        message: "Hanya tendik yang dapat mengubah data mahasiswa",
      });
    }

    const id = Number(req.params.id);

    if (!Number.isInteger(id) || id <= 0) {
      return res.status(400).json({
        message: "ID mahasiswa tidak valid",
      });
    }

    // Body sudah divalidasi oleh updateMahasiswaSchema.
    const { nama, email, nim, programStudi, peminatan } =
      req.body as UpdateMahasiswaInput;

    const emailNormalized = email;
    const nimNormalized = nim;

    const result = await db.transaction(async (tx) => {
      const [data] = await tx
        .select()
        .from(mahasiswa)
        .innerJoin(users, eq(mahasiswa.userId, users.id))
        .where(eq(mahasiswa.id, id))
        .limit(1)
        .for("update");

      if (!data) {
        return {
          status: 404 as const,
          body: { message: "Mahasiswa tidak ditemukan" },
        };
      }

      const [simatLink] = await tx
        .select({ id: userAuthProviders.id })
        .from(userAuthProviders)
        .where(
          and(
            eq(userAuthProviders.userId, data.users.id),
            eq(userAuthProviders.provider, SIMAT_PROVIDER)
          )
        )
        .limit(1)
        .for("update");

      // Identitas akun yang tertaut SIMAT adalah snapshot terverifikasi.
      // Tendik tetap boleh memperbarui peminatan, tetapi tidak boleh
      // mengubah nama/email/NIM/program studi lokal akun tersebut.
      if (simatLink) {
        const identityChanged =
          nama !== data.users.nama ||
          emailNormalized !== data.users.email ||
          nimNormalized !== data.mahasiswa.nim ||
          programStudi !== data.mahasiswa.programStudi;

        if (identityChanged) {
          return {
            status: 409 as const,
            body: {
              message:
                "Identitas mahasiswa yang tertaut ke SIMAT tidak dapat diubah. Hanya peminatan yang dapat diperbarui.",
            },
          };
        }
      }

      const [existingEmail] = await tx
        .select({ id: users.id })
        .from(users)
        .where(eq(users.email, emailNormalized))
        .limit(1);

      if (existingEmail && existingEmail.id !== data.users.id) {
        return {
          status: 409 as const,
          body: { message: "Email sudah digunakan" },
        };
      }

      const [existingNim] = await tx
        .select({ id: mahasiswa.id })
        .from(mahasiswa)
        .where(eq(mahasiswa.nim, nimNormalized))
        .limit(1);

      if (existingNim && existingNim.id !== id) {
        return {
          status: 409 as const,
          body: { message: "NIM sudah digunakan" },
        };
      }

      await tx
        .update(users)
        .set({
          nama,
          email: emailNormalized,
        })
        .where(eq(users.id, data.users.id));

      await tx
        .update(mahasiswa)
        .set({
          nim: nimNormalized,
          programStudi,
          peminatan: peminatan ? peminatan : null,
        })
        .where(eq(mahasiswa.id, id));

      return {
        status: 200 as const,
        body: { message: "Data mahasiswa berhasil diperbarui" },
      };
    });

    return res.status(result.status).json(result.body);
  } catch (error) {
    next(error);
  }
};


export const deleteMahasiswa = async (
  req: AuthRequest,
  res: Response,
  next: NextFunction
) => {
  try {
    if (req.user?.role !== "tendik") {
      return res.status(403).json({
        message: "Hanya tendik yang dapat menghapus data mahasiswa",
      });
    }

    const id = Number(req.params.id);

    if (!Number.isInteger(id) || id <= 0) {
      return res.status(400).json({
        message: "ID mahasiswa tidak valid",
      });
    }

    const [data] = await db
      .select()
      .from(mahasiswa)
      .where(eq(mahasiswa.id, id))
      .limit(1);

    if (!data) {
      return res.status(404).json({
        message: "Mahasiswa tidak ditemukan",
      });
    }

    await db
      .delete(mahasiswa)
      .where(eq(mahasiswa.id, id));

    await db
      .delete(users)
      .where(eq(users.id, data.userId));

    return res.status(200).json({
      message: "Data mahasiswa berhasil dihapus",
    });
  } catch (error) {
    next(error);
  }
};


