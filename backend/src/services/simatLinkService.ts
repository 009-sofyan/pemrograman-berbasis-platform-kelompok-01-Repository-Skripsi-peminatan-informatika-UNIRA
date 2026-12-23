import { and, desc, eq } from "drizzle-orm";

import { db } from "../db/index.js";
import { simatLinkRequests } from "../db/simatLinkRequests.js";
import { userAuthProviders } from "../db/userAuthProviders.js";
import { users } from "../db/users.js";
import { AppError } from "../errors/AppError.js";

export const SIMAT_PROVIDER = "simat" as const;

export const PENDING_LINK_MESSAGE =
  "Identitas SIMAT terverifikasi. Permintaan penautan akun menunggu verifikasi Tendik sebelum dapat digunakan.";

export type DbTransaction = Parameters<
  Parameters<typeof db.transaction>[0]
>[0];

export interface PendingSimatLinkRequest {
  id: number;
  provider: string;
  providerUserId: string;
  targetUserId: number | null;
  isNewAccount: boolean;
  simatNama: string;
  simatEmail: string;
  simatProgramStudi: string;
  simatStatusAkademik: string;
}

export async function findPendingLinkRequestByUser(
  tx: DbTransaction,
  userId: number
): Promise<PendingSimatLinkRequest | null> {
  const [row] = await tx
    .select({
      id: simatLinkRequests.id,
      provider: simatLinkRequests.provider,
      providerUserId: simatLinkRequests.providerUserId,
      targetUserId: simatLinkRequests.targetUserId,
      isNewAccount: simatLinkRequests.isNewAccount,
      simatNama: simatLinkRequests.simatNama,
      simatEmail: simatLinkRequests.simatEmail,
      simatProgramStudi: simatLinkRequests.simatProgramStudi,
      simatStatusAkademik: simatLinkRequests.simatStatusAkademik,
    })
    .from(simatLinkRequests)
    .where(
      and(
        eq(simatLinkRequests.provider, SIMAT_PROVIDER),
        eq(simatLinkRequests.targetUserId, userId),
        eq(simatLinkRequests.status, "PENDING")
      )
    )
    .orderBy(desc(simatLinkRequests.id))
    .limit(1)
    .for("update");

  return row ?? null;
}

/**
 * Memastikan email SIMAT tidak dimiliki akun Repository lain. Email hanya
 * dipakai untuk deteksi konflik, bukan bukti kepemilikan akun.
 */
export async function assertSimatEmailAvailable(
  tx: DbTransaction,
  email: string,
  targetUserId: number
): Promise<void> {
  const [owner] = await tx
    .select({ id: users.id })
    .from(users)
    .where(eq(users.email, email.trim().toLowerCase()))
    .limit(1);

  if (owner && owner.id !== targetUserId) {
    throw new AppError(
      409,
      "Email SIMAT sudah terhubung ke akun Repository lain"
    );
  }
}

/**
 * Membuat tautan provider SIMAT secara transaksional beserta penyelesaian
 * permintaan penautan (bila ada). Semua konflik keunikan diperiksa sebelum
 * insert agar pesan kesalahan jelas; constraint unik database tetap menjadi
 * lapisan terakhir.
 */
export async function createSimatProviderLink(
  tx: DbTransaction,
  params: {
    userId: number;
    actorId: number;
    nim: string;
    requestId: number | null;
  }
): Promise<void> {
  const { userId, actorId, nim, requestId } = params;
  const now = new Date();

  const [subjectLink] = await tx
    .select({
      id: userAuthProviders.id,
      userId: userAuthProviders.userId,
    })
    .from(userAuthProviders)
    .where(
      and(
        eq(userAuthProviders.provider, SIMAT_PROVIDER),
        eq(userAuthProviders.providerUserId, nim)
      )
    )
    .limit(1)
    .for("update");

  if (subjectLink && subjectLink.userId !== userId) {
    throw new AppError(409, "Identitas SIMAT sudah tertaut ke akun lain");
  }

  const [userLink] = await tx
    .select({
      id: userAuthProviders.id,
      providerUserId: userAuthProviders.providerUserId,
    })
    .from(userAuthProviders)
    .where(
      and(
        eq(userAuthProviders.userId, userId),
        eq(userAuthProviders.provider, SIMAT_PROVIDER)
      )
    )
    .limit(1)
    .for("update");

  if (userLink && userLink.providerUserId !== nim) {
    throw new AppError(409, "Akun sudah tertaut ke identitas SIMAT lain");
  }

  if (subjectLink && userLink) {
    await tx
      .update(userAuthProviders)
      .set({ lastVerifiedAt: now, verifiedBy: actorId })
      .where(eq(userAuthProviders.id, userLink.id));
  } else if (subjectLink) {
    // Kondisi tidak konsisten: subjek tertaut ke user ini tetapi baris
    // (user_id, provider) tidak ditemukan. Perlakukan sebagai konflik.
    throw new AppError(409, "Tautan identitas SIMAT tidak konsisten");
  } else if (userLink) {
    throw new AppError(409, "Tautan identitas SIMAT tidak konsisten");
  } else {
    await tx.insert(userAuthProviders).values({
      userId,
      provider: SIMAT_PROVIDER,
      providerUserId: nim,
      linkedAt: now,
      lastVerifiedAt: now,
      verifiedBy: actorId,
    });
  }

  if (requestId !== null) {
    await tx
      .update(simatLinkRequests)
      .set({
        status: "APPROVED",
        reviewedBy: actorId,
        reviewedAt: now,
        rejectReason: null,
      })
      .where(
        and(
          eq(simatLinkRequests.id, requestId),
          eq(simatLinkRequests.status, "PENDING")
        )
      );
  }
}

export async function rejectPendingLinkRequestByUser(
  tx: DbTransaction,
  userId: number,
  actorId: number,
  reason: string
): Promise<void> {
  await tx
    .update(simatLinkRequests)
    .set({
      status: "REJECTED",
      rejectReason: reason,
      reviewedBy: actorId,
      reviewedAt: new Date(),
    })
    .where(
      and(
        eq(simatLinkRequests.provider, SIMAT_PROVIDER),
        eq(simatLinkRequests.targetUserId, userId),
        eq(simatLinkRequests.status, "PENDING")
      )
    );
}
