import { randomBytes } from "node:crypto";
import bcrypt from "bcrypt";
import jwt, { type SignOptions } from "jsonwebtoken";
import { and, eq } from "drizzle-orm";

import {
  getJwtExpiresIn,
  getJwtSecret,
  isProduction,
} from "../config/env.js";
import { getSimatConfig, type SimatConfig } from "../config/simat.js";
import { db } from "../db/index.js";
import { mahasiswa } from "../db/mahasiswa.js";
import { users } from "../db/users.js";
import {
  buildSimatIdentityClaims,
  composeUserProfile,
  type UserProfile,
} from "./profileService.js";
import type { SimatIdentityClaims } from "./simat/identity.js";
import { getSimatClient } from "./simat/provider.js";
import { SimatError, type SimatProfile } from "./simat/types.js";
import { validateSimatProfile } from "./simat/validation.js";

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

/**
 * Login mahasiswa melalui SIMAT.
 *
 * Alur:
 * 1. Minta access token SIMAT memakai NIM + password (hanya di memori).
 * 2. Ambil profil terverifikasi dari SIMAT.
 * 3. Validasi tipe akun, NIM, program studi Informatika, dan status akademik.
 * 4. Cocokkan dengan akun Repository berdasarkan NIM (bukan email).
 * 5. Terbitkan JWT Repository hanya untuk akun ACTIVE yang sudah terhubung.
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
    // Bila dua permintaan berbarengan membuat akun untuk NIM yang sama,
    // ulangi pencocokan sekali agar permintaan kedua memakai akun yang sudah
    // ada dan tidak membuat duplikat.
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

  return db.transaction(async (tx) => {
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
        return {
          type: "review",
          message:
            "Email SIMAT sudah terhubung ke akun Repository lain. " +
            "Hubungi Tendik untuk peninjauan sebelum akun dihubungkan.",
        };
      }

      return resolveExistingAccount(byNim, profile, config);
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
      .limit(1);

    if (byEmail) {
      const samePendingClaim =
        byEmail.role === "mahasiswa" &&
        byEmail.status === "PENDING_VERIFICATION" &&
        (byEmail.claimNim ?? "").trim() === nim;

      if (samePendingClaim) {
        return { type: "pending", message: PENDING_MESSAGE };
      }

      return {
        type: "review",
        message:
          "Email SIMAT sudah terhubung ke akun Repository lain. " +
          "Hubungi Tendik untuk peninjauan sebelum akun dihubungkan.",
      };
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
      .limit(1);

    if (byClaimNim) {
      if (byClaimNim.status === "PENDING_VERIFICATION") {
        // Email SIMAT yang sama dengan klaim lokal dianggap milik orang yang
        // sama. Bila email berbeda, ada kemungkinan klaim dibuat pihak lain,
        // jadi harus ditinjau Tendik dan tidak boleh langsung dianggap pending.
        const claimEmail = (byClaimNim.email ?? "").trim().toLowerCase();

        if (claimEmail === email) {
          return { type: "pending", message: PENDING_MESSAGE };
        }
      }

      return {
        type: "review",
        message:
          "Data akun dengan NIM ini perlu ditinjau. " +
          "Hubungi Tendik untuk peninjauan.",
      };
    }

    // Akun baru tetap mengikuti mekanisme persetujuan Tendik. Baris
    // `mahasiswa` dibuat pada transaksi persetujuan yang sudah ada, bukan di
    // sini. Password SIMAT tidak disimpan; kolom password diisi hash acak
    // yang tidak diketahui siapa pun.
    const randomPasswordHash = await bcrypt.hash(
      randomBytes(32).toString("hex"),
      BCRYPT_ROUNDS
    );

    await tx.insert(users).values({
      nama: profile.nama.trim(),
      email,
      password: randomPasswordHash,
      role: "mahasiswa",
      status: "PENDING_VERIFICATION",
      claimNim: nim,
      claimProgramStudi: config.prodiNama,
    });

    return { type: "pending", message: PENDING_MESSAGE };
  });
}

function resolveExistingAccount(
  user: MatchedUser,
  profile: SimatProfile,
  config: SimatConfig
): SimatLoginResult {
  if (user.role !== "mahasiswa") {
    return {
      type: "review",
      message:
        "Akun dengan NIM ini bukan akun mahasiswa. " +
        "Hubungi Tendik untuk peninjauan.",
    };
  }

  if (user.status === "PENDING_VERIFICATION") {
    return { type: "pending", message: PENDING_MESSAGE };
  }

  if (user.status === "REJECTED") {
    const reason = user.rejectReason?.trim();

    return {
      type: "review",
      message: reason
        ? `Akun kamu ditolak oleh Tendik. Alasan: ${reason}`
        : "Akun kamu ditolak oleh Tendik.",
    };
  }

  return activeResult(user, profile, config);
}
