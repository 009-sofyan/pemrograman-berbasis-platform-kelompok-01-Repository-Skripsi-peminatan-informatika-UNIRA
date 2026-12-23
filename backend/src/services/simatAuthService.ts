import { randomBytes } from "node:crypto";
import bcrypt from "bcrypt";
import jwt, { type SignOptions } from "jsonwebtoken";
import { and, eq, ne } from "drizzle-orm";

import {
  getJwtExpiresIn,
  getJwtSecret,
  isProduction,
} from "../config/env.js";
import { getSimatConfig, type SimatConfig } from "../config/simat.js";
import { db } from "../db/index.js";
import { mahasiswa } from "../db/mahasiswa.js";
import {
  simatLinkRequests,
  type SimatLinkRequestStatus,
} from "../db/simatLinkRequests.js";
import { userAuthProviders } from "../db/userAuthProviders.js";
import { users } from "../db/users.js";
import { AppError } from "../errors/AppError.js";
import {
  buildSimatIdentityClaims,
  composeUserProfile,
  resolveSimatSnapshotThumbnail,
  type UserProfile,
} from "./profileService.js";
import type { SimatIdentityClaims } from "./simat/identity.js";
import { getSimatClient } from "./simat/provider.js";
import { SimatError, type SimatProfile } from "./simat/types.js";
import { validateSimatProfile } from "./simat/validation.js";
import {
  PENDING_LINK_MESSAGE,
  SIMAT_PROVIDER,
  type DbTransaction,
} from "./simatLinkService.js";

const BCRYPT_ROUNDS = 10;

const PENDING_MESSAGE =
  "Identitas SIMAT terverifikasi. Akun kamu menunggu verifikasi Tendik sebelum dapat digunakan.";

/**
 * Pesan khusus saat token SIMAT berhasil diperoleh tetapi profil tidak dapat
 * diambil/diverifikasi (mis. `GET /v1/saya` masih 403). Kredensial dianggap
 * benar oleh SIMAT, namun identitas mahasiswa belum terbukti sehingga sesi
 * Repository tidak boleh diterbitkan.
 */
export const SIMAT_PROFILE_UNVERIFIED_MESSAGE =
  "Autentikasi SIMAT berhasil, tetapi profil mahasiswa belum dapat diverifikasi.";

export type SimatLoginResult =
  | { type: "active"; token: string; user: UserProfile }
  | { type: "pending"; message: string }
  | { type: "review"; message: string }
  | { type: "unverified"; message: string };

interface MatchedUser {
  id: number;
  nama: string;
  email: string;
  role: "mahasiswa" | "kaprodi" | "tendik";
  status: "ACTIVE" | "PENDING_VERIFICATION" | "REJECTED";
  rejectReason: string | null;
  avatarUrl: string | null;
  createdAt: Date | null;
  nim: string;
  programStudi: string;
  peminatan: string | null;
}

interface ExistingLinkRequest {
  id: number;
  status: SimatLinkRequestStatus;
  rejectReason: string | null;
  targetUserId: number | null;
  isNewAccount: boolean;
}

function isDuplicateEntry(error: unknown): boolean {
  return (
    typeof error === "object" &&
    error !== null &&
    (error as { code?: unknown }).code === "ER_DUP_ENTRY"
  );
}

function signRepositoryToken(
  user: MatchedUser,
  simat: SimatIdentityClaims
): string {
  return jwt.sign(
    {
      id: user.id,
      email: user.email,
      role: user.role,
      authProvider: "simat",
      simat,
    },
    getJwtSecret(),
    {
      algorithm: "HS256",
      expiresIn: getJwtExpiresIn() as NonNullable<
        SignOptions["expiresIn"]
      >,
    }
  );
}

function activeResult(
  user: MatchedUser,
  profile: SimatProfile,
  config: SimatConfig
): SimatLoginResult {
  const identity = buildSimatIdentityClaims(profile, config);
  const userProfile = composeUserProfile(
    {
      id: user.id,
      nama: user.nama,
      email: user.email,
      role: "mahasiswa",
      createdAt: user.createdAt,
      avatarUrl: user.avatarUrl,
      nim: user.nim,
      programStudi: user.programStudi,
      peminatan: user.peminatan,
    },
    identity
  );

  return {
    type: "active",
    token: signRepositoryToken(user, identity),
    user: userProfile,
  };
}

function rejectedMessage(reason: string | null | undefined): string {
  const trimmed = (reason ?? "").trim();

  return trimmed
    ? `Penautan akun SIMAT ditolak oleh Tendik. Alasan: ${trimmed}`
    : "Penautan akun SIMAT ditolak oleh Tendik.";
}

function accountRejectedMessage(reason: string | null | undefined): string {
  const trimmed = (reason ?? "").trim();

  return trimmed
    ? `Akun kamu ditolak oleh Tendik. Alasan: ${trimmed}`
    : "Akun kamu ditolak oleh Tendik.";
}

function reviewResult(message: string): SimatLoginResult {
  return { type: "review", message };
}

function pendingResult(message: string): SimatLoginResult {
  return { type: "pending", message };
}

interface LinkRequestInput {
  nim: string;
  nama: string;
  email: string;
  programStudi: string;
  statusAkademik: string;
  thumbnail: string | null;
  targetUserId: number;
  isNewAccount: boolean;
}

/**
 * Membuat atau memakai ulang permintaan penautan untuk identitas SIMAT.
 * Mengembalikan `false` bila permintaan yang sudah ada terikat ke akun lain
 * sehingga Tendik perlu meninjaunya secara manual.
 */
async function upsertLinkRequest(
  tx: DbTransaction,
  existing: ExistingLinkRequest | null,
  input: LinkRequestInput
): Promise<boolean> {
  // Satu akun hanya boleh memiliki satu permintaan penautan aktif. Bila akun
  // sudah memiliki permintaan PENDING untuk identitas SIMAT lain, jangan
  // menambah/menimpa permintaan baru; Tendik perlu meninjau konflik tersebut.
  const [conflictingPending] = await tx
    .select({ id: simatLinkRequests.id })
    .from(simatLinkRequests)
    .where(
      and(
        eq(simatLinkRequests.provider, SIMAT_PROVIDER),
        eq(simatLinkRequests.targetUserId, input.targetUserId),
        eq(simatLinkRequests.status, "PENDING"),
        ne(simatLinkRequests.providerUserId, input.nim)
      )
    )
    .limit(1)
    .for("update");

  if (conflictingPending) {
    return false;
  }

  if (existing) {
    if (
      existing.targetUserId !== null &&
      existing.targetUserId !== input.targetUserId
    ) {
      return false;
    }

    await tx
      .update(simatLinkRequests)
      .set({
        simatNama: input.nama,
        simatEmail: input.email,
        simatProgramStudi: input.programStudi,
        simatStatusAkademik: input.statusAkademik,
        simatThumbnail: input.thumbnail,
        targetUserId: input.targetUserId,
        isNewAccount: input.isNewAccount,
      })
      .where(eq(simatLinkRequests.id, existing.id));

    return true;
  }

  await tx.insert(simatLinkRequests).values({
    provider: SIMAT_PROVIDER,
    providerUserId: input.nim,
    simatNama: input.nama,
    simatEmail: input.email,
    simatProgramStudi: input.programStudi,
    simatStatusAkademik: input.statusAkademik,
    simatThumbnail: input.thumbnail,
    targetUserId: input.targetUserId,
    isNewAccount: input.isNewAccount,
    status: "PENDING",
  });

  return true;
}

/**
 * Menyegarkan snapshot identitas SIMAT yang sudah disetujui saat pemilik
 * tautan berhasil login ulang. Hanya baris APPROVED yang cocok dengan tautan
 * pengguna yang diperbarui; baris berstatus lain tidak pernah ditimpa.
 */
async function refreshApprovedLinkSnapshot(
  tx: DbTransaction,
  input: LinkRequestInput
): Promise<void> {
  const [existing] = await tx
    .select({
      id: simatLinkRequests.id,
      status: simatLinkRequests.status,
      targetUserId: simatLinkRequests.targetUserId,
    })
    .from(simatLinkRequests)
    .where(
      and(
        eq(simatLinkRequests.provider, SIMAT_PROVIDER),
        eq(simatLinkRequests.providerUserId, input.nim)
      )
    )
    .limit(1)
    .for("update");

  if (existing) {
    if (
      existing.status === "APPROVED" &&
      existing.targetUserId === input.targetUserId
    ) {
      await tx
        .update(simatLinkRequests)
        .set({
          simatNama: input.nama,
          simatEmail: input.email,
          simatProgramStudi: input.programStudi,
          simatStatusAkademik: input.statusAkademik,
          simatThumbnail: input.thumbnail,
        })
        .where(eq(simatLinkRequests.id, existing.id));
    }

    return;
  }

  // Tautan lama yang dibuat sebelum alur permintaan SIMAT tetap memperoleh
  // snapshot terverifikasi dari login yang baru saja lolos validasi.
  await tx.insert(simatLinkRequests).values({
    provider: SIMAT_PROVIDER,
    providerUserId: input.nim,
    simatNama: input.nama,
    simatEmail: input.email,
    simatProgramStudi: input.programStudi,
    simatStatusAkademik: input.statusAkademik,
    simatThumbnail: input.thumbnail,
    targetUserId: input.targetUserId,
    isNewAccount: false,
    status: "APPROVED",
    reviewedAt: new Date(),
  });
}

/**
 * Login mahasiswa melalui SIMAT.
 *
 * Alur:
 * 1. Minta access token SIMAT memakai NIM + password (hanya di memori).
 * 2. Ambil profil terverifikasi dari SIMAT.
 * 3. Validasi tipe akun, NIM, program studi Informatika, dan status akademik.
 * 4. Periksa tautan persisten `user_auth_providers`. Hanya tautan yang sudah
 *    disetujui Tendik yang dapat menerbitkan sesi.
 * 5. Bila belum tertaut (termasuk akun lama yang NIM-nya cocok), buat
 *    permintaan penautan untuk ditinjau Tendik. Akun lama tidak pernah
 *    ditautkan otomatis hanya karena NIM atau email sama.
 * 6. Akun baru tetap dibuat `PENDING_VERIFICATION` dan ditautkan secara
 *    transaksional saat Tendik menyetujui pendaftaran/penautan.
 *
 * Password dan token SIMAT tidak pernah disimpan atau dicatat.
 */
export async function loginWithSimat(
  nimRaw: string,
  password: string
): Promise<SimatLoginResult> {
  const config = getSimatConfig();

  if (!config.enabled) {
    throw new SimatError(
      "config",
      503,
      "Login SIMAT belum diaktifkan."
    );
  }

  if (config.mode === "mock" && isProduction) {
    throw new SimatError(
      "config",
      503,
      "Mode mock SIMAT tidak diizinkan di production."
    );
  }

  if (config.prodiInformatika.length === 0) {
    throw new SimatError(
      "config",
      503,
      "Program studi Informatika untuk SIMAT belum dikonfigurasi."
    );
  }

  // Status akademik wajib dibatasi. Daftar kosong tidak boleh berarti
  // "semua status diterima".
  if (config.allowedStatuses.length === 0) {
    throw new SimatError(
      "config",
      503,
      "Status akademik yang diizinkan untuk SIMAT belum dikonfigurasi."
    );
  }

  // Tipe akun resmi juga wajib diketahui sebelum menghubungi SIMAT. Nilai
  // kosong berarti konfigurasi belum lengkap (fail-closed).
  if (!config.expectedType) {
    throw new SimatError(
      "config",
      503,
      "Tipe akun SIMAT yang diizinkan belum dikonfigurasi."
    );
  }

  if (config.prodiNama.length > 100) {
    throw new SimatError(
      "config",
      503,
      "Nama program studi pada konfigurasi SIMAT terlalu panjang."
    );
  }

  const nim = nimRaw.trim();
  const client = getSimatClient();

  const tokens = await client.requestToken(nim, password);

  // Token SIMAT sudah diperoleh, tetapi identitas belum terbukti sampai profil
  // berhasil diambil dan divalidasi. Bila endpoint profil ditolak/gagal (mis.
  // 403 yang masih berlangsung), hentikan alur di sini: tidak ada sesi
  // Repository, tidak ada profil pengganti, dan token tetap hanya di memori.
  let profile: SimatProfile;

  try {
    profile = await client.fetchProfile(tokens.accessToken);
  } catch (error) {
    if (error instanceof SimatError) {
      // Hanya kategori/kind yang dicatat; token, NIM, dan isi respons tidak.
      console.info(`[simat:login] profile_unverified kind=${error.kind}`);

      return {
        type: "unverified",
        message: SIMAT_PROFILE_UNVERIFIED_MESSAGE,
      };
    }

    throw error;
  }

  validateSimatProfile(profile, nim, config);

  try {
    return await matchAndAuthenticate(profile, config);
  } catch (error) {
    // Bila dua permintaan berbarengan membuat akun/permintaan penautan untuk
    // NIM yang sama, ulangi pencocokan sekali agar permintaan kedua memakai
    // baris yang sudah ada dan tidak membuat duplikat.
    if (isDuplicateEntry(error)) {
      return matchAndAuthenticate(profile, config);
    }

    throw error;
  }
}

async function matchAndAuthenticate(
  profile: SimatProfile,
  config: SimatConfig
): Promise<SimatLoginResult> {
  const nim = profile.nim.trim();
  const email = profile.email.trim().toLowerCase();
  const nama = profile.nama.trim();
  const statusAkademik = profile.status.trim();
  const snapshotThumbnail = resolveSimatSnapshotThumbnail(
    profile.thumbnail,
    config
  );

  return db.transaction(async (tx) => {
    // 1. Tautan persisten yang sudah disetujui Tendik menjadi satu-satunya
    //    jalur yang boleh menerbitkan sesi SIMAT.
    const [link] = await tx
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

    if (link) {
      const [linked] = await tx
        .select({
          id: users.id,
          nama: users.nama,
          email: users.email,
          role: users.role,
          status: users.status,
          rejectReason: users.rejectReason,
          avatarUrl: users.avatarUrl,
          createdAt: users.createdAt,
          nim: mahasiswa.nim,
          programStudi: mahasiswa.programStudi,
          peminatan: mahasiswa.peminatan,
        })
        .from(users)
        .leftJoin(mahasiswa, eq(mahasiswa.userId, users.id))
        .where(eq(users.id, link.userId))
        .limit(1)
        .for("update");

      if (!linked || linked.role !== "mahasiswa") {
        return reviewResult(
          "Akun yang tertaut ke identitas SIMAT bukan akun mahasiswa. " +
            "Hubungi Tendik untuk peninjauan."
        );
      }

      // Tautan persisten wajib cocok dengan NIM mahasiswa milik akun. Jika
      // berbeda, jangan terbitkan sesi; Tendik perlu meninjau data tautan.
      if (linked.nim === null || linked.nim !== nim) {
        return reviewResult(
          "NIM akun Repository tidak sesuai dengan identitas SIMAT yang terverifikasi. " +
            "Hubungi Tendik untuk peninjauan."
        );
      }

      if (linked.status === "PENDING_VERIFICATION") {
        return pendingResult(PENDING_MESSAGE);
      }

      if (linked.status === "REJECTED") {
        return reviewResult(accountRejectedMessage(linked.rejectReason));
      }

      if (linked.programStudi === null) {
        return reviewResult(
          "Data mahasiswa pada tautan SIMAT belum lengkap. " +
            "Hubungi Tendik untuk peninjauan."
        );
      }

      await tx
        .update(userAuthProviders)
        .set({ lastVerifiedAt: new Date() })
        .where(eq(userAuthProviders.id, link.id));

      await refreshApprovedLinkSnapshot(tx, {
        nim,
        nama,
        email,
        programStudi: config.prodiNama,
        statusAkademik,
        thumbnail: snapshotThumbnail,
        targetUserId: linked.id,
        isNewAccount: false,
      });

      return activeResult(
        {
          id: linked.id,
          nama: linked.nama,
          email: linked.email,
          role: "mahasiswa",
          status: linked.status,
          rejectReason: linked.rejectReason,
          avatarUrl: linked.avatarUrl,
          createdAt: linked.createdAt,
          nim: linked.nim,
          programStudi: linked.programStudi,
          peminatan: linked.peminatan,
        },
        profile,
        config
      );
    }

    const [existingRequestRow] = await tx
      .select({
        id: simatLinkRequests.id,
        status: simatLinkRequests.status,
        rejectReason: simatLinkRequests.rejectReason,
        targetUserId: simatLinkRequests.targetUserId,
        isNewAccount: simatLinkRequests.isNewAccount,
      })
      .from(simatLinkRequests)
      .where(
        and(
          eq(simatLinkRequests.provider, SIMAT_PROVIDER),
          eq(simatLinkRequests.providerUserId, nim)
        )
      )
      .limit(1)
      .for("update");

    const existingRequest: ExistingLinkRequest | null = existingRequestRow
      ? {
          id: existingRequestRow.id,
          status: existingRequestRow.status,
          rejectReason: existingRequestRow.rejectReason,
          targetUserId: existingRequestRow.targetUserId,
          isNewAccount: existingRequestRow.isNewAccount,
        }
      : null;

    if (existingRequest?.status === "REJECTED") {
      return reviewResult(rejectedMessage(existingRequest.rejectReason));
    }

    if (existingRequest?.status === "APPROVED") {
      return reviewResult(
        "Tautan akun SIMAT perlu ditinjau ulang oleh Tendik. " +
          "Hubungi Tendik untuk peninjauan."
      );
    }

    const requestInput = (
      targetUserId: number,
      isNewAccount: boolean
    ): LinkRequestInput => ({
      nim,
      nama,
      email,
      programStudi: config.prodiNama,
      statusAkademik,
      thumbnail: snapshotThumbnail,
      targetUserId,
      isNewAccount,
    });

    // 2. Akun lama dengan NIM yang sama. Identitas SIMAT sudah terverifikasi,
    //    tetapi tautan tetap harus disetujui Tendik (tidak ada akses otomatis).
    const [byNim] = await tx
      .select({
        id: users.id,
        nama: users.nama,
        email: users.email,
        role: users.role,
        status: users.status,
        rejectReason: users.rejectReason,
        avatarUrl: users.avatarUrl,
        createdAt: users.createdAt,
        nim: mahasiswa.nim,
        programStudi: mahasiswa.programStudi,
        peminatan: mahasiswa.peminatan,
      })
      .from(mahasiswa)
      .innerJoin(users, eq(mahasiswa.userId, users.id))
      .where(eq(mahasiswa.nim, nim))
      .limit(1)
      .for("update");

    if (byNim) {
      // NIM sudah memiliki data mahasiswa Repository, tetapi bila email SIMAT
      // ternyata dimiliki akun Repository lain, ini konflik identitas. Jangan
      // langsung menautkan; kirim ke peninjauan Tendik.
      const [emailOwner] = await tx
        .select({ id: users.id })
        .from(users)
        .where(eq(users.email, email))
        .limit(1);

      if (emailOwner && emailOwner.id !== byNim.id) {
        // Tetap catat permintaan agar Tendik dapat melihat konflik identitas
        // dan memutuskan. Persetujuan tetap akan ditolak selama email SIMAT
        // masih dimiliki akun Repository lain.
        const saved = await upsertLinkRequest(
          tx,
          existingRequest,
          requestInput(byNim.id, false)
        );

        if (!saved) {
          return reviewResult(
            "Permintaan penautan akun SIMAT untuk identitas ini sedang ditinjau Tendik. " +
              "Hubungi Tendik untuk peninjauan."
          );
        }

        return reviewResult(
          "Email SIMAT sudah terhubung ke akun Repository lain. " +
            "Hubungi Tendik untuk peninjauan sebelum akun dihubungkan."
        );
      }

      if (byNim.role !== "mahasiswa") {
        return reviewResult(
          "Akun dengan NIM ini bukan akun mahasiswa. " +
            "Hubungi Tendik untuk peninjauan."
        );
      }

      if (byNim.status === "PENDING_VERIFICATION") {
        return pendingResult(PENDING_MESSAGE);
      }

      if (byNim.status === "REJECTED") {
        return reviewResult(accountRejectedMessage(byNim.rejectReason));
      }

      const [userLink] = await tx
        .select({ providerUserId: userAuthProviders.providerUserId })
        .from(userAuthProviders)
        .where(
          and(
            eq(userAuthProviders.userId, byNim.id),
            eq(userAuthProviders.provider, SIMAT_PROVIDER)
          )
        )
        .limit(1);

      if (userLink && userLink.providerUserId !== nim) {
        return reviewResult(
          "Akun Repository dengan NIM ini sudah tertaut ke identitas SIMAT lain. " +
            "Hubungi Tendik untuk peninjauan."
        );
      }

      const saved = await upsertLinkRequest(
        tx,
        existingRequest,
        requestInput(byNim.id, false)
      );

      if (!saved) {
        return reviewResult(
          "Permintaan penautan akun SIMAT untuk identitas ini sedang ditinjau Tendik. " +
            "Hubungi Tendik untuk peninjauan."
        );
      }

      return pendingResult(PENDING_LINK_MESSAGE);
    }

    const [byEmail] = await tx
      .select({
        id: users.id,
        role: users.role,
        status: users.status,
        claimNim: users.claimNim,
      })
      .from(users)
      .where(eq(users.email, email))
      .limit(1)
      .for("update");

    if (byEmail) {
      const samePendingClaim =
        byEmail.role === "mahasiswa" &&
        byEmail.status === "PENDING_VERIFICATION" &&
        (byEmail.claimNim ?? "").trim() === nim;

      if (samePendingClaim) {
        const saved = await upsertLinkRequest(
          tx,
          existingRequest,
          requestInput(byEmail.id, true)
        );

        if (!saved) {
          return reviewResult(
            "Permintaan penautan akun SIMAT untuk identitas ini sedang ditinjau Tendik. " +
              "Hubungi Tendik untuk peninjauan."
          );
        }

        return pendingResult(PENDING_MESSAGE);
      }

      // Email sudah dimiliki akun lain. Catat untuk ditinjau Tendik, tetapi
      // jangan pernah menganggap kecocokan email sebagai bukti kepemilikan.
      const conflictTargetIsNew =
        byEmail.role === "mahasiswa" &&
        byEmail.status === "PENDING_VERIFICATION";
      const saved = await upsertLinkRequest(
        tx,
        existingRequest,
        requestInput(byEmail.id, conflictTargetIsNew)
      );

      if (!saved) {
        return reviewResult(
          "Permintaan penautan akun SIMAT untuk identitas ini sedang ditinjau Tendik. " +
            "Hubungi Tendik untuk peninjauan."
        );
      }

      return reviewResult(
        "Email SIMAT sudah terhubung ke akun Repository lain. " +
          "Hubungi Tendik untuk peninjauan sebelum akun dihubungkan."
      );
    }

    const [byClaimNim] = await tx
      .select({
        id: users.id,
        email: users.email,
        role: users.role,
        status: users.status,
      })
      .from(users)
      .where(and(eq(users.role, "mahasiswa"), eq(users.claimNim, nim)))
      .limit(1)
      .for("update");

    if (byClaimNim) {
      const conflictTargetIsNew =
        byClaimNim.role === "mahasiswa" &&
        byClaimNim.status === "PENDING_VERIFICATION";
      const saved = await upsertLinkRequest(
        tx,
        existingRequest,
        requestInput(byClaimNim.id, conflictTargetIsNew)
      );

      if (!saved) {
        return reviewResult(
          "Permintaan penautan akun SIMAT untuk identitas ini sedang ditinjau Tendik. " +
            "Hubungi Tendik untuk peninjauan."
        );
      }

      return reviewResult(
        "Data akun dengan NIM ini perlu ditinjau. " +
          "Hubungi Tendik untuk peninjauan."
      );
    }

    // Bila masih ada permintaan tertaut ke akun lain yang belum selesai,
    // jangan membuat akun baru; Tendik perlu meninjau pemetaan tersebut.
    if (existingRequest && existingRequest.targetUserId !== null) {
      return reviewResult(
        "Permintaan penautan akun SIMAT untuk identitas ini sedang ditinjau Tendik. " +
          "Hubungi Tendik untuk peninjauan."
      );
    }

    // 3. Akun baru tetap mengikuti mekanisme persetujuan Tendik. Baris
    //    `mahasiswa` dan tautan provider dibuat pada transaksi persetujuan
    //    Tendik, bukan di sini. Password SIMAT tidak disimpan; kolom password
    //    diisi hash acak yang tidak diketahui siapa pun.
    const randomPasswordHash = await bcrypt.hash(
      randomBytes(32).toString("hex"),
      BCRYPT_ROUNDS
    );

    const [insertedUser] = await tx.insert(users).values({
      nama,
      email,
      password: randomPasswordHash,
      role: "mahasiswa",
      status: "PENDING_VERIFICATION",
      claimNim: nim,
      claimProgramStudi: config.prodiNama,
    });

    const saved = await upsertLinkRequest(
      tx,
      existingRequest,
      requestInput(insertedUser.insertId, true)
    );

    if (!saved) {
      throw new AppError(
        409,
        "Permintaan penautan akun SIMAT perlu ditinjau Tendik."
      );
    }

    return pendingResult(PENDING_MESSAGE);
  });
}
