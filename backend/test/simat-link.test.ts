import test, { after, before } from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import request from "supertest";
import bcrypt from "bcrypt";
import type express from "express";

import {
  SimatError,
  type SimatClient,
  type SimatProfile,
} from "../src/services/simat/types.js";

process.env.NODE_ENV = "test";
process.env.JWT_SECRET = crypto.randomBytes(32).toString("hex");
process.env.JWT_EXPIRES_IN = "1h";
process.env.LOGIN_RATE_LIMIT_MAX = "1000";
process.env.REGISTER_RATE_LIMIT_MAX = "1000";
process.env.API_RATE_LIMIT_MAX = "10000";
process.env.UPLOAD_RATE_LIMIT_MAX = "1000";
process.env.SIMAT_RATE_LIMIT_MAX = "10000";
process.env.SIMAT_ENABLED = "true";
process.env.SIMAT_MODE = "mock";
process.env.SIMAT_PRODI_INFORMATIKA = "INFORMATIKA-MOCK";
process.env.SIMAT_PRODI_NAMA = "Informatika";
process.env.SIMAT_ALLOWED_STATUS = "aktif";
process.env.SIMAT_EXPECTED_TYPE = "mhs";
process.env.SIMAT_PHOTO_ENABLED = "false";

const INFORMATIKA = "INFORMATIKA-MOCK";
const SIMAT_PASSWORD = "SimatPass#123";
const LOCAL_PASSWORD = "LocalPass123!";

interface InsertResult {
  insertId: number;
  affectedRows: number;
}

interface UserDbRow {
  id: number;
  nama: string;
  email: string;
  password: string;
  role: "mahasiswa" | "kaprodi" | "tendik";
  status: "ACTIVE" | "PENDING_VERIFICATION" | "REJECTED";
  claim_nim: string | null;
  claim_program_studi: string | null;
  verified_by: number | null;
  verified_at: Date | null;
  reject_reason: string | null;
}

interface LinkRequestRow {
  id: number;
  provider: string;
  provider_user_id: string;
  simat_nama: string;
  simat_email: string;
  simat_program_studi: string;
  simat_status_akademik: string;
  target_user_id: number | null;
  is_new_account: number | boolean;
  status: "PENDING" | "APPROVED" | "REJECTED";
  reviewed_by: number | null;
  reviewed_at: Date | null;
  reject_reason: string | null;
}

interface ProviderRow {
  id: number;
  user_id: number;
  provider: string;
  provider_user_id: string;
  linked_at: Date;
  last_verified_at: Date | null;
  verified_by: number | null;
}

class FakeSimatClient implements SimatClient {
  private readonly accounts = new Map<
    string,
    { password: string; profile: SimatProfile }
  >();

  reset(): void {
    this.accounts.clear();
  }

  set(
    nim: string,
    password: string,
    overrides: Partial<SimatProfile> = {}
  ): void {
    this.accounts.set(nim, {
      password,
      profile: {
        nim,
        nama: "Mahasiswa Fiktif SIMAT",
        email: `fiktif-${nim}@example.test`,
        prodi: INFORMATIKA,
        status: "aktif",
        type: "mhs",
        ...overrides,
      },
    });
  }

  async requestToken(nim: string, password: string) {
    const akun = this.accounts.get(nim.trim());

    if (!akun || akun.password !== password) {
      throw new SimatError(
        "invalid_credentials",
        401,
        "NIM atau password SIMAT salah."
      );
    }

    return { accessToken: `fake-access:${nim.trim()}` };
  }

  async fetchProfile(accessToken: string): Promise<SimatProfile> {
    if (!accessToken.startsWith("fake-access:")) {
      throw new SimatError(
        "invalid_credentials",
        401,
        "Sesi SIMAT tidak valid. Silakan coba lagi."
      );
    }

    const nim = accessToken.slice("fake-access:".length);
    const akun = this.accounts.get(nim);

    if (!akun) {
      throw new SimatError(
        "invalid_credentials",
        401,
        "Sesi SIMAT tidak valid. Silakan coba lagi."
      );
    }

    return akun.profile;
  }
}

let app: express.Express;
let pool: {
  query: (sql: string, values?: unknown[]) => Promise<[unknown, unknown]>;
  end: () => Promise<void>;
};
let fake: FakeSimatClient;

const suffix = crypto.randomBytes(6).toString("hex");
const base = crypto.randomInt(100_000_000, 700_000_000);

const oldNim = String(base + 1);
const newNim = String(base + 2);
const newEmailConflictNim = String(base + 3);
const regNim = String(base + 4);
const raceNim = String(base + 5);
const oldConflictNim = String(base + 6);
const dupTargetNim = String(base + 7);
const ownerNim = String(base + 8);
const wrongNim = String(base + 9);
const dupOtherSimatNim = String(base + 10);
const mismatchLinkedSimatNim = String(base + 11);
const mismatchLinkedLocalNim = String(base + 12);
const guardExistingSimatNim = String(base + 13);
const guardNewSimatNim = String(base + 14);
const dedupPendingNimOld = String(base + 15);
const dedupPendingNimNew = String(base + 16);
const guardLocalNim = String(base + 17);

function email(tag: string): string {
  return `tautan-${tag}-${suffix}@example.test`;
}

const tendikEmail = email("tendik");
const kaprodiEmail = email("kaprodi");
const oldEmail = email("lama");
const simatOldEmail = email("lama-simat");
const ownerEmail = email("pemilik-email");
const oldConflictEmail = email("lama-konflik");
const raceEmail = email("balapan");
const raceHolderEmail = email("pemegang-nim");
const newEmail = email("baru");
const regEmail = email("registrasi");
const dupEmail = email("ganda");
const mismatchLinkEmail = email("nim-tidak-cocok");
const mismatchLinkSimatEmail = email("nim-tidak-cocok-simat");
const guardEmail = email("guard-pending");
const guardExistingSimatEmail = email("guard-pending-lama");
const dedupRegEmail = email("dedup-registrasi");
const dedupOldEmail = email("dedup-lama");
const dedupNewEmail = email("dedup-baru");
const oldPeminatan = "Rekayasa Perangkat Lunak";

const allEmails = [
  tendikEmail,
  kaprodiEmail,
  oldEmail,
  ownerEmail,
  oldConflictEmail,
  raceEmail,
  raceHolderEmail,
  newEmail,
  regEmail,
  dupEmail,
  mismatchLinkEmail,
  mismatchLinkSimatEmail,
  guardEmail,
  guardExistingSimatEmail,
  dedupRegEmail,
  dedupOldEmail,
  dedupNewEmail,
];

const allNims = [
  oldNim,
  newNim,
  newEmailConflictNim,
  regNim,
  raceNim,
  oldConflictNim,
  dupTargetNim,
  ownerNim,
  wrongNim,
  dupOtherSimatNim,
  mismatchLinkedSimatNim,
  mismatchLinkedLocalNim,
  guardExistingSimatNim,
  guardNewSimatNim,
  dedupPendingNimOld,
  dedupPendingNimNew,
  guardLocalNim,
];

let tendikId = 0;
let oldUserId = 0;
let oldPasswordHash = "";
let dedupRegUserId = 0;
let tendikToken = "";
let kaprodiToken = "";
let oldUserToken = "";

function authHeader(token: string): string {
  return `Bearer ${token}`;
}

function simatLogin(nim: string, password = SIMAT_PASSWORD) {
  return request(app).post("/api/auth/simat/login").send({ nim, password });
}

function localLogin(
  targetEmail: string,
  role: "mahasiswa" | "kaprodi" | "tendik"
) {
  return request(app).post("/api/auth/login").send({
    email: targetEmail,
    password: LOCAL_PASSWORD,
    role,
  });
}

async function createMahasiswa(params: {
  nama: string;
  email: string;
  nim: string;
  peminatan: string | null;
  role?: "mahasiswa" | "kaprodi" | "tendik";
  status?: "ACTIVE" | "PENDING_VERIFICATION" | "REJECTED";
}): Promise<{ id: number; passwordHash: string }> {
  const passwordHash = await bcrypt.hash(LOCAL_PASSWORD, 4);
  const [inserted] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status) VALUES (?, ?, ?, ?, ?)",
    [
      params.nama,
      params.email,
      passwordHash,
      params.role ?? "mahasiswa",
      params.status ?? "ACTIVE",
    ]
  )) as [InsertResult, unknown];

  if ((params.role ?? "mahasiswa") === "mahasiswa") {
    await pool.query(
      "INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan) VALUES (?, ?, ?, ?)",
      [inserted.insertId, params.nim, "Informatika", params.peminatan]
    );
  }

  return { id: inserted.insertId, passwordHash };
}

async function createStaff(
  role: "tendik" | "kaprodi",
  nama: string,
  targetEmail: string
): Promise<number> {
  const passwordHash = await bcrypt.hash(LOCAL_PASSWORD, 4);
  const [inserted] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status) VALUES (?, ?, ?, ?, 'ACTIVE')",
    [nama, targetEmail, passwordHash, role]
  )) as [InsertResult, unknown];

  return inserted.insertId;
}

async function findUserByEmail(targetEmail: string): Promise<UserDbRow | null> {
  const [rows] = await pool.query(
    `SELECT id, nama, email, password, role, status, claim_nim,
            claim_program_studi, verified_by, verified_at, reject_reason
     FROM users
     WHERE email = ?
     LIMIT 1`,
    [targetEmail]
  );

  return (rows as UserDbRow[])[0] ?? null;
}

async function findUserByClaimNim(targetNim: string): Promise<UserDbRow | null> {
  const [rows] = await pool.query(
    `SELECT id, nama, email, password, role, status, claim_nim,
            claim_program_studi, verified_by, verified_at, reject_reason
     FROM users
     WHERE claim_nim = ?
     LIMIT 1`,
    [targetNim]
  );

  return (rows as UserDbRow[])[0] ?? null;
}

async function countUsersByClaimNim(targetNim: string): Promise<number> {
  const [rows] = await pool.query(
    "SELECT COUNT(*) AS total FROM users WHERE claim_nim = ?",
    [targetNim]
  );

  return Number((rows as { total: number }[])[0]?.total ?? 0);
}

async function findRequestByNim(targetNim: string): Promise<LinkRequestRow | null> {
  const [rows] = await pool.query(
    `SELECT id, provider, provider_user_id, simat_nama, simat_email,
            simat_program_studi, simat_status_akademik, target_user_id,
            is_new_account, status, reviewed_by, reviewed_at, reject_reason
     FROM simat_link_requests
     WHERE provider = 'simat' AND provider_user_id = ?
     LIMIT 1`,
    [targetNim]
  );

  return (rows as LinkRequestRow[])[0] ?? null;
}

async function countRequestsByNim(targetNim: string): Promise<number> {
  const [rows] = await pool.query(
    "SELECT COUNT(*) AS total FROM simat_link_requests WHERE provider_user_id = ?",
    [targetNim]
  );

  return Number((rows as { total: number }[])[0]?.total ?? 0);
}

async function findProviderBySubject(
  targetNim: string
): Promise<ProviderRow | null> {
  const [rows] = await pool.query(
    `SELECT id, user_id, provider, provider_user_id, linked_at,
            last_verified_at, verified_by
     FROM user_auth_providers
     WHERE provider = 'simat' AND provider_user_id = ?
     LIMIT 1`,
    [targetNim]
  );

  return (rows as ProviderRow[])[0] ?? null;
}

async function findProvidersByUser(userId: number): Promise<ProviderRow[]> {
  const [rows] = await pool.query(
    `SELECT id, user_id, provider, provider_user_id, linked_at,
            last_verified_at, verified_by
     FROM user_auth_providers
     WHERE user_id = ? AND provider = 'simat'`,
    [userId]
  );

  return rows as ProviderRow[];
}

async function countMahasiswaByNim(targetNim: string): Promise<number> {
  const [rows] = await pool.query(
    "SELECT COUNT(*) AS total FROM mahasiswa WHERE nim = ?",
    [targetNim]
  );

  return Number((rows as { total: number }[])[0]?.total ?? 0);
}

async function findMahasiswaIdByUserId(userId: number): Promise<number> {
  const [rows] = await pool.query(
    "SELECT id FROM mahasiswa WHERE user_id = ? LIMIT 1",
    [userId]
  );
  const row = (rows as { id: number }[])[0];
  assert.ok(row);
  return row.id;
}

async function findMahasiswaByUserId(userId: number): Promise<{
  nim: string;
  program_studi: string;
  peminatan: string | null;
} | null> {
  const [rows] = await pool.query(
    "SELECT nim, program_studi, peminatan FROM mahasiswa WHERE user_id = ? LIMIT 1",
    [userId]
  );

  return (
    (rows as { nim: string; program_studi: string; peminatan: string | null }[])[0] ??
    null
  );
}

before(async () => {
  app = (await import("../src/app.js")).default;
  const dbModule = await import("../src/db/index.js");
  const providerModule = await import("../src/services/simat/provider.js");

  pool = dbModule.pool as unknown as typeof pool;
  fake = new FakeSimatClient();
  providerModule.setSimatClientForTesting(fake);

  tendikId = await createStaff("tendik", "Tendik Tautan", tendikEmail);
  await createStaff("kaprodi", "Kaprodi Tautan", kaprodiEmail);

  const old = await createMahasiswa({
    nama: "Mahasiswa Lama",
    email: oldEmail,
    nim: oldNim,
    peminatan: oldPeminatan,
  });
  oldUserId = old.id;
  oldPasswordHash = old.passwordHash;

  await createMahasiswa({
    nama: "Pemilik Email",
    email: ownerEmail,
    nim: ownerNim,
    peminatan: null,
  });

  await createMahasiswa({
    nama: "Mahasiswa Lama Konflik",
    email: oldConflictEmail,
    nim: oldConflictNim,
    peminatan: "Business Intelligence",
  });

  // Akun dengan tautan SIMAT yang NIM lokalnya sengaja tidak cocok.
  const mismatchLink = await createMahasiswa({
    nama: "Mahasiswa NIM Tidak Cocok",
    email: mismatchLinkEmail,
    nim: mismatchLinkedLocalNim,
    peminatan: null,
  });
  await pool.query(
    `INSERT INTO user_auth_providers
       (user_id, provider, provider_user_id, linked_at, last_verified_at, verified_by)
     VALUES (?, 'simat', ?, NOW(), NOW(), ?)`,
    [mismatchLink.id, mismatchLinkedSimatNim, tendikId]
  );
  await pool.query(
    `INSERT INTO simat_link_requests
       (provider, provider_user_id, simat_nama, simat_email,
        simat_program_studi, simat_status_akademik, target_user_id,
        is_new_account, status)
     VALUES ('simat', ?, 'Nama SIMAT Beda NIM', ?,
             'Informatika', 'aktif', ?, 0, 'APPROVED')`,
    [mismatchLinkedSimatNim, mismatchLinkSimatEmail, mismatchLink.id]
  );

  // Akun aktif yang sudah memiliki permintaan PENDING untuk identitas SIMAT
  // lain; login dengan identitas baru ke akun ini harus ditinjau Tendik.
  const guardUser = await createMahasiswa({
    nama: "Mahasiswa Guard Pending",
    email: guardEmail,
    nim: guardLocalNim,
    peminatan: null,
  });
  await pool.query(
    `INSERT INTO simat_link_requests
       (provider, provider_user_id, simat_nama, simat_email,
        simat_program_studi, simat_status_akademik, target_user_id,
        is_new_account, status)
     VALUES ('simat', ?, 'Nama SIMAT Guard Lama', ?,
             'Informatika', 'aktif', ?, 0, 'PENDING')`,
    [guardExistingSimatNim, guardExistingSimatEmail, guardUser.id]
  );

  // Registrasi PENDING dengan dua baris permintaan PENDING (data legacy)
  // untuk menguji pemilihan deterministik id terbaru.
  const dedupPasswordHash = await bcrypt.hash(LOCAL_PASSWORD, 4);
  const [dedupUserInserted] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status, claim_nim, claim_program_studi) VALUES (?, ?, ?, 'mahasiswa', 'PENDING_VERIFICATION', ?, ?)",
    [
      "Mahasiswa Registrasi Duplikat",
      dedupRegEmail,
      dedupPasswordHash,
      dedupPendingNimNew,
      "Informatika",
    ]
  )) as [InsertResult, unknown];
  dedupRegUserId = dedupUserInserted.insertId;
  await pool.query(
    `INSERT INTO simat_link_requests
       (provider, provider_user_id, simat_nama, simat_email,
        simat_program_studi, simat_status_akademik, target_user_id,
        is_new_account, status)
     VALUES
       ('simat', ?, 'Nama Dedup Lama', ?, 'Prodi Lama', 'aktif', ?, 1, 'PENDING'),
       ('simat', ?, 'Nama Dedup Baru', ?, 'Prodi Snapshot Terbaru', 'aktif', ?, 1, 'PENDING')`,
    [
      dedupPendingNimOld,
      dedupOldEmail,
      dedupRegUserId,
      dedupPendingNimNew,
      dedupNewEmail,
      dedupRegUserId,
    ]
  );

  const tendikLogin = await localLogin(tendikEmail, "tendik");
  assert.equal(tendikLogin.status, 200);
  tendikToken = String(tendikLogin.body.token);

  const kaprodiLogin = await localLogin(kaprodiEmail, "kaprodi");
  assert.equal(kaprodiLogin.status, 200);
  kaprodiToken = String(kaprodiLogin.body.token);

  const oldLogin = await localLogin(oldEmail, "mahasiswa");
  assert.equal(oldLogin.status, 200);
  oldUserToken = String(oldLogin.body.token);
});

after(async () => {
  try {
    if (pool) {
      const nimPlaceholders = allNims.map(() => "?").join(",");
      const emailPlaceholders = allEmails.map(() => "?").join(",");

      await pool.query(
        `DELETE FROM simat_link_requests
         WHERE provider_user_id IN (${nimPlaceholders})
            OR target_user_id IN (SELECT id FROM users WHERE email IN (${emailPlaceholders}))`,
        [...allNims, ...allEmails]
      );
      await pool.query(
        `DELETE FROM user_auth_providers
         WHERE provider_user_id IN (${nimPlaceholders})
            OR user_id IN (SELECT id FROM users WHERE email IN (${emailPlaceholders}))`,
        [...allNims, ...allEmails]
      );
      await pool.query(
        `DELETE FROM mahasiswa
         WHERE nim IN (${nimPlaceholders})
            OR user_id IN (SELECT id FROM users WHERE email IN (${emailPlaceholders}))`,
        [...allNims, ...allEmails]
      );
      await pool.query(
        `DELETE FROM users WHERE email IN (${emailPlaceholders})`,
        allEmails
      );
    }
  } finally {
    const providerModule = await import("../src/services/simat/provider.js");
    providerModule.setSimatClientForTesting(null);

    if (pool) {
      await pool.end();
    }
  }
});

test("antrean tautan SIMAT hanya dapat diakses Tendik", async () => {
  const anonymous = await request(app).get("/api/tendik/tautan-simat");
  assert.equal(anonymous.status, 401);

  const asMahasiswa = await request(app)
    .get("/api/tendik/tautan-simat")
    .set("Authorization", authHeader(oldUserToken));
  assert.equal(asMahasiswa.status, 403);

  const asMahasiswaApprove = await request(app)
    .post("/api/tendik/tautan-simat/1/setujui")
    .set("Authorization", authHeader(oldUserToken))
    .send({});
  assert.equal(asMahasiswaApprove.status, 403);

  const asKaprodi = await request(app)
    .get("/api/tendik/tautan-simat")
    .set("Authorization", authHeader(kaprodiToken));
  assert.equal(asKaprodi.status, 403);

  const invalidFilter = await request(app)
    .get("/api/tendik/tautan-simat")
    .query({ status: "DISABLED" })
    .set("Authorization", authHeader(tendikToken));
  assert.equal(invalidFilter.status, 400);

  const list = await request(app)
    .get("/api/tendik/tautan-simat")
    .query({ status: "PENDING", page: 1, limit: 10 })
    .set("Authorization", authHeader(tendikToken));

  assert.equal(list.status, 200);
  assert.equal(list.body.page, 1);
  assert.equal(list.body.limit, 10);
  assert.equal(typeof list.body.total, "number");
  assert.ok(Array.isArray(list.body.data));
  assert.equal(typeof list.body.counts.PENDING, "number");
  assert.equal(typeof list.body.counts.APPROVED, "number");
  assert.equal(typeof list.body.counts.REJECTED, "number");
});

test("akun lama dengan NIM sama tidak ditautkan otomatis; request Tendik dibuat", async () => {
  fake.reset();
  fake.set(oldNim, SIMAT_PASSWORD, {
    nama: "Nama SIMAT Lama",
    email: simatOldEmail,
  });

  const first = await simatLogin(oldNim);

  assert.equal(first.status, 202);
  assert.equal(first.body.pending, true);
  assert.equal(first.body.token, undefined);
  assert.match(String(first.body.message), /penautan akun/i);
  assert.match(String(first.body.message), /Tendik/i);
  assert.equal(JSON.stringify(first.body).includes("fake-access:"), false);

  const linkRequest = await findRequestByNim(oldNim);
  assert.ok(linkRequest);
  assert.equal(linkRequest.provider, "simat");
  assert.equal(linkRequest.provider_user_id, oldNim);
  assert.equal(linkRequest.simat_nama, "Nama SIMAT Lama");
  assert.equal(linkRequest.simat_email, simatOldEmail);
  assert.equal(linkRequest.simat_program_studi, "Informatika");
  assert.equal(linkRequest.simat_status_akademik, "aktif");
  assert.equal(linkRequest.target_user_id, oldUserId);
  assert.equal(Boolean(linkRequest.is_new_account), false);
  assert.equal(linkRequest.status, "PENDING");
  assert.equal(linkRequest.reviewed_by, null);
  assert.equal(linkRequest.reviewed_at, null);
  assert.equal(linkRequest.reject_reason, null);

  assert.equal(await findProviderBySubject(oldNim), null);
  assert.equal(await findProvidersByUser(oldUserId).then((rows) => rows.length), 0);

  const oldUser = await findUserByEmail(oldEmail);
  assert.ok(oldUser);
  assert.equal(oldUser.status, "ACTIVE");
  assert.equal(oldUser.email, oldEmail);
  assert.equal(oldUser.password, oldPasswordHash);
  assert.equal(await countMahasiswaByNim(oldNim), 1);

  // Login SIMAT berulang saat masih PENDING tidak membuat duplikat.
  const second = await simatLogin(oldNim);
  assert.equal(second.status, 202);
  assert.equal(second.body.token, undefined);
  assert.equal(await countRequestsByNim(oldNim), 1);
  assert.equal((await findRequestByNim(oldNim))?.id, linkRequest.id);
  assert.equal(await findProviderBySubject(oldNim), null);

  // Password/token SIMAT tidak pernah tersimpan pada tabel permintaan.
  const [rawRows] = await pool.query(
    "SELECT * FROM simat_link_requests WHERE id = ?",
    [linkRequest.id]
  );
  const raw = JSON.stringify(rawRows);
  assert.equal(raw.includes(SIMAT_PASSWORD), false);
  assert.equal(raw.includes("fake-access:"), false);

  // Login lokal akun lama tetap berfungsi selama menunggu Tendik.
  const local = await localLogin(oldEmail, "mahasiswa");
  assert.equal(local.status, 200);
  assert.ok(local.body.token);
});

test("persetujuan Tendik menautkan akun lama secara transaksional", async () => {
  const queue = await request(app)
    .get("/api/tendik/tautan-simat")
    .query({ status: "PENDING", q: oldNim })
    .set("Authorization", authHeader(tendikToken));

  assert.equal(queue.status, 200);
  const requestRow = (
    queue.body.data as Array<{
      id: number;
      providerUserId: string;
      simatEmail: string;
      target: {
        id: number;
        email: string;
        nim: string | null;
        status: string;
      } | null;
      password?: string;
    }>
  ).find((row) => row.providerUserId === oldNim);

  assert.ok(requestRow);
  assert.equal(requestRow.id, (await findRequestByNim(oldNim))?.id);
  assert.equal(requestRow.simatEmail, simatOldEmail);
  assert.equal(requestRow.target?.id, oldUserId);
  assert.equal(requestRow.target?.email, oldEmail);
  assert.equal(requestRow.target?.nim, oldNim);
  assert.equal(requestRow.target?.status, "ACTIVE");
  assert.equal(requestRow.password, undefined);
  assert.equal(JSON.stringify(queue.body).includes("fake-access:"), false);

  const invalidId = await request(app)
    .post("/api/tendik/tautan-simat/abc/setujui")
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(invalidId.status, 400);

  const missing = await request(app)
    .post("/api/tendik/tautan-simat/999999999/setujui")
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(missing.status, 404);

  const approve = await request(app)
    .post(`/api/tendik/tautan-simat/${requestRow.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({});

  assert.equal(approve.status, 200);
  assert.equal(approve.body.data.id, requestRow.id);
  assert.equal(approve.body.data.userId, oldUserId);
  assert.equal(approve.body.data.nim, oldNim);
  assert.equal(approve.body.data.isNewAccount, false);

  const provider = await findProviderBySubject(oldNim);
  assert.ok(provider);
  assert.equal(provider.user_id, oldUserId);
  assert.equal(provider.provider, "simat");
  assert.equal(provider.provider_user_id, oldNim);
  assert.ok(provider.linked_at);
  assert.ok(provider.last_verified_at);
  assert.equal(provider.verified_by, tendikId);

  const requestAfter = await findRequestByNim(oldNim);
  assert.ok(requestAfter);
  assert.equal(requestAfter.status, "APPROVED");
  assert.equal(requestAfter.reviewed_by, tendikId);
  assert.ok(requestAfter.reviewed_at);
  assert.equal(requestAfter.reject_reason, null);

  // Akun lama tidak diduplikasi dan data Repository tidak tertimpa.
  const oldUser = await findUserByEmail(oldEmail);
  assert.ok(oldUser);
  assert.equal(oldUser.status, "ACTIVE");
  assert.equal(oldUser.email, oldEmail);
  assert.equal(oldUser.password, oldPasswordHash);
  assert.equal(await countMahasiswaByNim(oldNim), 1);
  const mahasiswaRow = await findMahasiswaByUserId(oldUserId);
  assert.ok(mahasiswaRow);
  assert.equal(mahasiswaRow.nim, oldNim);
  assert.equal(mahasiswaRow.peminatan, oldPeminatan);

  // Persetujuan ulang ditolak dan tidak mengubah tautan.
  const approveAgain = await request(app)
    .post(`/api/tendik/tautan-simat/${requestRow.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(approveAgain.status, 409);
  assert.match(String(approveAgain.body.message), /sudah diproses/i);

  const rejectApproved = await request(app)
    .post(`/api/tendik/tautan-simat/${requestRow.id}/tolak`)
    .set("Authorization", authHeader(tendikToken))
    .send({ alasan: "Sudah disetujui" });
  assert.equal(rejectApproved.status, 409);
});

test("login SIMAT akun lama yang sudah tertaut berhasil dan berulang", async () => {
  fake.reset();
  fake.set(oldNim, SIMAT_PASSWORD, {
    nama: "Nama SIMAT Lama",
    email: simatOldEmail,
  });

  const beforeProvider = await findProviderBySubject(oldNim);
  assert.ok(beforeProvider);
  const linkedAt = new Date(beforeProvider.linked_at).getTime();

  // Mundurkan last_verified_at agar pembaruan saat login dapat diamati.
  await pool.query(
    "UPDATE user_auth_providers SET last_verified_at = '2020-01-01 00:00:00' WHERE id = ?",
    [beforeProvider.id]
  );

  const login = await simatLogin(oldNim);
  assert.equal(login.status, 200);
  assert.ok(login.body.token);
  assert.equal(JSON.stringify(login.body).includes("fake-access:"), false);

  const user = login.body.user;
  assert.equal(user.nama, "Nama SIMAT Lama");
  assert.equal(user.email, simatOldEmail);
  assert.equal(user.accountEmail, oldEmail);
  assert.equal(user.role, "mahasiswa");
  assert.equal(user.nim, oldNim);
  assert.equal(user.programStudi, "Informatika");
  assert.equal(user.peminatan, oldPeminatan);
  assert.equal(user.statusAkademik, "aktif");
  assert.equal(user.authProvider, "simat");
  assert.equal(user.simatVerified, true);
  assert.equal(user.identityLocked, true);

  const afterFirst = await findProviderBySubject(oldNim);
  assert.ok(afterFirst);
  assert.ok(new Date(afterFirst.last_verified_at as Date).getTime() > Date.UTC(2020, 0, 1));
  assert.equal(new Date(afterFirst.linked_at).getTime(), linkedAt);
  assert.equal(await findProvidersByUser(oldUserId).then((rows) => rows.length), 1);

  const profile = await request(app)
    .get("/api/auth/me")
    .set("Authorization", authHeader(String(login.body.token)));
  assert.equal(profile.status, 200);
  assert.equal(profile.body.user.nim, oldNim);
  assert.equal(profile.body.user.peminatan, oldPeminatan);

  // Login berulang memakai tautan yang sama dan memperbarui verifikasi.
  await pool.query(
    "UPDATE user_auth_providers SET last_verified_at = '2021-01-01 00:00:00' WHERE id = ?",
    [afterFirst.id]
  );
  const second = await simatLogin(oldNim);
  assert.equal(second.status, 200);
  assert.ok(second.body.token);
  const afterSecond = await findProviderBySubject(oldNim);
  assert.ok(afterSecond);
  assert.equal(afterSecond.id, afterFirst.id);
  assert.ok(new Date(afterSecond.last_verified_at as Date).getTime() > Date.UTC(2021, 0, 1));
  assert.equal(await findProvidersByUser(oldUserId).then((rows) => rows.length), 1);

  // Snapshot APPROVED disegarkan dari login terbaru tanpa baris duplikat.
  const [snapshotRows] = await pool.query(
    `SELECT simat_nama, simat_email, simat_program_studi,
            simat_status_akademik, simat_thumbnail, target_user_id, status
     FROM simat_link_requests
     WHERE provider = 'simat' AND provider_user_id = ?`,
    [oldNim]
  );
  const snapshots = snapshotRows as Array<{
    simat_nama: string;
    simat_email: string;
    simat_program_studi: string;
    simat_status_akademik: string;
    simat_thumbnail: string | null;
    target_user_id: number | null;
    status: string;
  }>;
  assert.equal(snapshots.length, 1);
  assert.equal(snapshots[0].status, "APPROVED");
  assert.equal(snapshots[0].target_user_id, oldUserId);
  assert.equal(snapshots[0].simat_nama, "Nama SIMAT Lama");
  assert.equal(snapshots[0].simat_email, simatOldEmail);
  assert.equal(snapshots[0].simat_program_studi, "Informatika");
  assert.equal(snapshots[0].simat_status_akademik, "aktif");
  assert.equal(snapshots[0].simat_thumbnail, null);

  // Login lokal tetap berfungsi.
  const local = await localLogin(oldEmail, "mahasiswa");
  assert.equal(local.status, 200);
  assert.ok(local.body.token);

  // Token SIMAT tetap tidak boleh mengakses endpoint Tendik.
  const crossRole = await request(app)
    .get("/api/tendik/tautan-simat")
    .set("Authorization", authHeader(String(login.body.token)));
  assert.equal(crossRole.status, 403);
  const crossRoleApprove = await request(app)
    .post(`/api/tendik/tautan-simat/${(await findRequestByNim(oldNim))?.id}/setujui`)
    .set("Authorization", authHeader(String(login.body.token)))
    .send({});
  assert.equal(crossRoleApprove.status, 403);
});

test("email conflict: akun baru dengan email milik akun lain ditolak dan dicatat untuk Tendik", async () => {
  fake.reset();
  fake.set(newEmailConflictNim, SIMAT_PASSWORD, {
    nama: "Konflik Email Baru",
    email: ownerEmail,
  });

  const res = await simatLogin(newEmailConflictNim);
  assert.equal(res.status, 403);
  assert.equal(res.body.token, undefined);
  assert.match(String(res.body.message), /peninjauan/i);
  assert.equal(await countUsersByClaimNim(newEmailConflictNim), 0);
  assert.equal(await findProviderBySubject(newEmailConflictNim), null);

  const owner = await findUserByEmail(ownerEmail);
  assert.ok(owner);
  const linkRequest = await findRequestByNim(newEmailConflictNim);
  assert.ok(linkRequest);
  assert.equal(linkRequest.target_user_id, owner.id);
  assert.equal(Boolean(linkRequest.is_new_account), false);
  assert.equal(linkRequest.status, "PENDING");
  assert.equal(linkRequest.simat_email, ownerEmail);

  // Tendik tidak dapat menyetujui karena NIM target tidak sesuai.
  const approve = await request(app)
    .post(`/api/tendik/tautan-simat/${linkRequest.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(approve.status, 409);
  assert.match(String(approve.body.message), /NIM akun tidak sesuai/i);
  assert.equal(await findProviderBySubject(newEmailConflictNim), null);
  assert.equal((await findRequestByNim(newEmailConflictNim))?.status, "PENDING");

  // Tendik menolak dengan alasan; alasan tampil saat login berikutnya.
  const reason = "Email SIMAT sudah dipakai akun Repository lain";
  const reject = await request(app)
    .post(`/api/tendik/tautan-simat/${linkRequest.id}/tolak`)
    .set("Authorization", authHeader(tendikToken))
    .send({ alasan: reason });
  assert.equal(reject.status, 200);

  const rejected = await findRequestByNim(newEmailConflictNim);
  assert.ok(rejected);
  assert.equal(rejected.status, "REJECTED");
  assert.equal(rejected.reject_reason, reason);
  assert.equal(rejected.reviewed_by, tendikId);

  const afterReject = await simatLogin(newEmailConflictNim);
  assert.equal(afterReject.status, 403);
  assert.match(String(afterReject.body.message), /ditolak oleh Tendik/i);
  assert.ok(String(afterReject.body.message).includes(reason));
  assert.equal(afterReject.body.token, undefined);
  assert.equal(await countRequestsByNim(newEmailConflictNim), 1);
  assert.equal(await findProviderBySubject(newEmailConflictNim), null);
});

test("email conflict: akun lama dengan email SIMAT milik akun lain tidak ditautkan", async () => {
  fake.reset();
  fake.set(oldConflictNim, SIMAT_PASSWORD, {
    nama: "Konflik Email Lama",
    email: ownerEmail,
  });

  const res = await simatLogin(oldConflictNim);
  assert.equal(res.status, 403);
  assert.equal(res.body.token, undefined);
  assert.match(String(res.body.message), /peninjauan/i);
  assert.equal(await findProviderBySubject(oldConflictNim), null);

  const conflictUser = await findUserByEmail(oldConflictEmail);
  assert.ok(conflictUser);
  const initialHash = conflictUser.password;
  assert.equal(conflictUser.status, "ACTIVE");
  assert.match(initialHash, /^\$2[aby]\$/);

  const linkRequest = await findRequestByNim(oldConflictNim);
  assert.ok(linkRequest);
  assert.equal(linkRequest.target_user_id, conflictUser.id);
  assert.equal(Boolean(linkRequest.is_new_account), false);
  assert.equal(linkRequest.status, "PENDING");

  // Persetujuan ditolak karena email SIMAT masih dimiliki akun lain.
  const approve = await request(app)
    .post(`/api/tendik/tautan-simat/${linkRequest.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(approve.status, 409);
  assert.match(String(approve.body.message), /Email SIMAT sudah terhubung/i);
  assert.equal(await findProviderBySubject(oldConflictNim), null);
  assert.equal((await findRequestByNim(oldConflictNim))?.status, "PENDING");

  const conflictAfter = await findUserByEmail(oldConflictEmail);
  assert.ok(conflictAfter);
  assert.equal(conflictAfter.status, "ACTIVE");
  assert.equal(conflictAfter.password, initialHash);

  const reject = await request(app)
    .post(`/api/tendik/tautan-simat/${linkRequest.id}/tolak`)
    .set("Authorization", authHeader(tendikToken))
    .send({ alasan: "Email tidak sesuai identitas" });
  assert.equal(reject.status, 200);
  assert.equal((await findRequestByNim(oldConflictNim))?.status, "REJECTED");
  assert.equal(await findProviderBySubject(oldConflictNim), null);

  // Akun lama tetap dapat login lokal dengan password lamanya.
  const local = await localLogin(oldConflictEmail, "mahasiswa");
  assert.equal(local.status, 200);
  assert.ok(local.body.token);
});

test("akun baru SIMAT tetap PENDING dan ditautkan saat disetujui Tendik", async () => {
  fake.reset();
  fake.set(newNim, SIMAT_PASSWORD, {
    nama: "Mahasiswa Baru SIMAT",
    email: newEmail,
  });

  const first = await simatLogin(newNim);
  assert.equal(first.status, 202);
  assert.equal(first.body.pending, true);
  assert.equal(first.body.token, undefined);
  assert.match(String(first.body.message), /menunggu verifikasi Tendik/i);

  const created = await findUserByClaimNim(newNim);
  assert.ok(created);
  assert.equal(created.role, "mahasiswa");
  assert.equal(created.status, "PENDING_VERIFICATION");
  assert.equal(created.email, newEmail);
  assert.equal(created.claim_nim, newNim);
  assert.equal(created.claim_program_studi, "Informatika");
  assert.notEqual(created.password, SIMAT_PASSWORD);
  assert.match(created.password, /^\$2[aby]\$/);
  const simatPasswordMatches = await bcrypt.compare(SIMAT_PASSWORD, created.password);
  assert.equal(simatPasswordMatches, false);
  assert.equal(await countMahasiswaByNim(newNim), 0);

  const linkRequest = await findRequestByNim(newNim);
  assert.ok(linkRequest);
  assert.equal(linkRequest.target_user_id, created.id);
  assert.equal(Boolean(linkRequest.is_new_account), true);
  assert.equal(linkRequest.status, "PENDING");

  const second = await simatLogin(newNim);
  assert.equal(second.status, 202);
  assert.equal(await countUsersByClaimNim(newNim), 1);
  assert.equal(await countRequestsByNim(newNim), 1);

  const queue = await request(app)
    .get("/api/tendik/tautan-simat")
    .query({ status: "PENDING", q: newNim })
    .set("Authorization", authHeader(tendikToken));
  assert.equal(queue.status, 200);
  const queueRow = (
    queue.body.data as Array<{
      id: number;
      providerUserId: string;
      isNewAccount: boolean;
      target: { id: number; status: string; nim: string | null } | null;
    }>
  ).find((row) => row.providerUserId === newNim);
  assert.ok(queueRow);
  assert.equal(queueRow.isNewAccount, true);
  assert.equal(queueRow.target?.id, created.id);
  assert.equal(queueRow.target?.status, "PENDING_VERIFICATION");
  assert.equal(queueRow.target?.nim, null);

  const approve = await request(app)
    .post(`/api/tendik/tautan-simat/${linkRequest.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(approve.status, 200);
  assert.equal(approve.body.data.isNewAccount, true);
  assert.equal(approve.body.data.userId, created.id);
  assert.equal(approve.body.data.nim, newNim);
  assert.match(String(approve.body.message), /diaktifkan/i);

  const active = await findUserByEmail(newEmail);
  assert.ok(active);
  assert.equal(active.status, "ACTIVE");
  assert.equal(active.verified_by, tendikId);
  assert.ok(active.verified_at);
  assert.equal(active.reject_reason, null);
  assert.equal(active.password, created.password);

  const mahasiswaRow = await findMahasiswaByUserId(created.id);
  assert.ok(mahasiswaRow);
  assert.equal(mahasiswaRow.nim, newNim);
  assert.equal(mahasiswaRow.program_studi, "Informatika");
  assert.equal(mahasiswaRow.peminatan, null);
  assert.equal(await countMahasiswaByNim(newNim), 1);

  const provider = await findProviderBySubject(newNim);
  assert.ok(provider);
  assert.equal(provider.user_id, created.id);
  assert.equal(provider.verified_by, tendikId);
  assert.ok(provider.linked_at);
  assert.ok(provider.last_verified_at);

  const requestAfter = await findRequestByNim(newNim);
  assert.ok(requestAfter);
  assert.equal(requestAfter.status, "APPROVED");
  assert.equal(requestAfter.reviewed_by, tendikId);

  const login = await simatLogin(newNim);
  assert.equal(login.status, 200);
  assert.ok(login.body.token);
  assert.equal(login.body.user.nim, newNim);
  assert.equal(login.body.user.nama, "Mahasiswa Baru SIMAT");
  assert.equal(login.body.user.email, newEmail);
  assert.equal(login.body.user.role, "mahasiswa");
  assert.equal(login.body.user.authProvider, "simat");
  assert.equal(login.body.user.simatVerified, true);
  assert.equal(JSON.stringify(login.body).includes("fake-access:"), false);

  const repeat = await simatLogin(newNim);
  assert.equal(repeat.status, 200);
  assert.equal(await findProvidersByUser(created.id).then((rows) => rows.length), 1);

  // Password SIMAT tidak pernah dapat dipakai untuk login lokal.
  const local = await localLogin(newEmail, "mahasiswa");
  assert.equal(local.status, 401);
  const localWithSimatPassword = await request(app).post("/api/auth/login").send({
    email: newEmail,
    password: SIMAT_PASSWORD,
    role: "mahasiswa",
  });
  assert.equal(localWithSimatPassword.status, 401);
  assert.equal(localWithSimatPassword.body.token, undefined);

  const approveAgain = await request(app)
    .post(`/api/tendik/tautan-simat/${linkRequest.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(approveAgain.status, 409);
});

test("NIM yang diambil akun lain sebelum persetujuan menggagalkan approve secara transaksional", async () => {
  fake.reset();
  fake.set(raceNim, SIMAT_PASSWORD, {
    nama: "Mahasiswa Balapan",
    email: raceEmail,
  });

  const login = await simatLogin(raceNim);
  assert.equal(login.status, 202);
  assert.equal(login.body.token, undefined);

  const pendingUser = await findUserByClaimNim(raceNim);
  assert.ok(pendingUser);
  assert.equal(pendingUser.status, "PENDING_VERIFICATION");
  const linkRequest = await findRequestByNim(raceNim);
  assert.ok(linkRequest);
  assert.equal(Boolean(linkRequest.is_new_account), true);

  // Akun lain mengambil NIM tersebut sebelum Tendik memproses antrean.
  await createMahasiswa({
    nama: "Pemegang NIM Baru",
    email: raceHolderEmail,
    nim: raceNim,
    peminatan: null,
  });

  const approve = await request(app)
    .post(`/api/tendik/tautan-simat/${linkRequest.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(approve.status, 409);
  assert.match(String(approve.body.message), /NIM sudah terdaftar/i);

  // Rollback: tidak ada perubahan parsial pada user, mahasiswa, tautan, request.
  const pendingAfter = await findUserByClaimNim(raceNim);
  assert.ok(pendingAfter);
  assert.equal(pendingAfter.id, pendingUser.id);
  assert.equal(pendingAfter.status, "PENDING_VERIFICATION");
  assert.equal(await findMahasiswaByUserId(pendingUser.id), null);
  assert.equal(await findProviderBySubject(raceNim), null);
  assert.equal((await findRequestByNim(raceNim))?.status, "PENDING");
  assert.equal((await findRequestByNim(raceNim))?.reviewed_by, null);

  const reject = await request(app)
    .post(`/api/tendik/tautan-simat/${linkRequest.id}/tolak`)
    .set("Authorization", authHeader(tendikToken))
    .send({ alasan: "NIM sudah dipakai akun lain" });
  assert.equal(reject.status, 200);

  const rejected = await findUserByClaimNim(raceNim);
  assert.ok(rejected);
  assert.equal(rejected.status, "REJECTED");
  assert.equal(rejected.reject_reason, "NIM sudah dipakai akun lain");
  assert.equal(rejected.verified_by, tendikId);
  assert.equal(await findProviderBySubject(raceNim), null);

  // Penolakan tidak mengubah akun mahasiswa yang sudah memegang NIM.
  const holder = await findUserByEmail(raceHolderEmail);
  assert.ok(holder);
  assert.equal(holder.status, "ACTIVE");
  assert.equal(await countMahasiswaByNim(raceNim), 1);

  const afterReject = await simatLogin(raceNim);
  assert.equal(afterReject.status, 403);
  assert.match(String(afterReject.body.message), /ditolak oleh Tendik/i);
  assert.equal(afterReject.body.token, undefined);
});

test("akun baru SIMAT dapat disetujui lewat antrean registrasi dan NIM wajib cocok", async () => {
  fake.reset();
  fake.set(regNim, SIMAT_PASSWORD, {
    nama: "Mahasiswa Registrasi SIMAT",
    email: regEmail,
  });

  const login = await simatLogin(regNim);
  assert.equal(login.status, 202);
  assert.equal(login.body.token, undefined);

  const pendingUser = await findUserByEmail(regEmail);
  assert.ok(pendingUser);
  assert.equal(pendingUser.status, "PENDING_VERIFICATION");
  assert.equal(pendingUser.claim_nim, regNim);
  const linkRequest = await findRequestByNim(regNim);
  assert.ok(linkRequest);
  assert.equal(linkRequest.target_user_id, pendingUser.id);

  const wrongNimApprove = await request(app)
    .post(`/api/tendik/registrasi/${pendingUser.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({ nim: wrongNim, programStudi: "Informatika" });
  assert.equal(wrongNimApprove.status, 409);
  assert.match(String(wrongNimApprove.body.message), /identitas SIMAT/i);

  const stillPending = await findUserByEmail(regEmail);
  assert.ok(stillPending);
  assert.equal(stillPending.status, "PENDING_VERIFICATION");
  assert.equal(await findMahasiswaByUserId(pendingUser.id), null);
  assert.equal(await findProviderBySubject(regNim), null);
  assert.equal((await findRequestByNim(regNim))?.status, "PENDING");

  const approve = await request(app)
    .post(`/api/tendik/registrasi/${pendingUser.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({ nim: regNim, programStudi: "Informatika" });
  assert.equal(approve.status, 200);

  const active = await findUserByEmail(regEmail);
  assert.ok(active);
  assert.equal(active.status, "ACTIVE");
  assert.equal(active.verified_by, tendikId);

  const mahasiswaRow = await findMahasiswaByUserId(pendingUser.id);
  assert.ok(mahasiswaRow);
  assert.equal(mahasiswaRow.nim, regNim);
  assert.equal(mahasiswaRow.program_studi, "Informatika");

  const provider = await findProviderBySubject(regNim);
  assert.ok(provider);
  assert.equal(provider.user_id, pendingUser.id);
  assert.equal(provider.provider, "simat");
  assert.equal(provider.provider_user_id, regNim);
  assert.equal(provider.verified_by, tendikId);

  const requestAfter = await findRequestByNim(regNim);
  assert.ok(requestAfter);
  assert.equal(requestAfter.status, "APPROVED");
  assert.equal(requestAfter.reviewed_by, tendikId);

  const simat = await simatLogin(regNim);
  assert.equal(simat.status, 200);
  assert.ok(simat.body.token);
  assert.equal(simat.body.user.nim, regNim);

  // User yang sudah aktif tidak dapat disetujui ulang lewat antrean tautan.
  const linkApproveAgain = await request(app)
    .post(`/api/tendik/tautan-simat/${linkRequest.id}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(linkApproveAgain.status, 409);
});

test("konflik tautan ganda dan constraint unik provider ditolak", async () => {
  const dup = await createMahasiswa({
    nama: "Mahasiswa Tautan Ganda",
    email: dupEmail,
    nim: dupTargetNim,
    peminatan: "Smart Agriculture",
  });

  // Akun sudah tertaut ke identitas SIMAT lain.
  await pool.query(
    `INSERT INTO user_auth_providers
       (user_id, provider, provider_user_id, linked_at, last_verified_at, verified_by)
     VALUES (?, 'simat', ?, NOW(), NOW(), ?)`,
    [dup.id, dupOtherSimatNim, tendikId]
  );

  // Request yang mencoba menautkan identitas SIMAT kedua ke akun yang sama.
  const [insertedRequest] = (await pool.query(
    `INSERT INTO simat_link_requests
       (provider, provider_user_id, simat_nama, simat_email, simat_program_studi,
        simat_status_akademik, target_user_id, is_new_account, status)
     VALUES ('simat', ?, 'Nama SIMAT Kedua', ?, 'Informatika', 'aktif', ?, 0, 'PENDING')`,
    [dupTargetNim, email("kedua"), dup.id]
  )) as [InsertResult, unknown];

  const approve = await request(app)
    .post(`/api/tendik/tautan-simat/${insertedRequest.insertId}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({});
  assert.equal(approve.status, 409);
  assert.match(String(approve.body.message), /tertaut ke identitas SIMAT lain/i);

  const requestAfter = await findRequestByNim(dupTargetNim);
  assert.ok(requestAfter);
  assert.equal(requestAfter.status, "PENDING");
  assert.equal(requestAfter.reviewed_by, null);

  const links = await findProvidersByUser(dup.id);
  assert.equal(links.length, 1);
  assert.equal(links[0]?.provider_user_id, dupOtherSimatNim);
  assert.equal(await findProviderBySubject(dupTargetNim), null);

  // Constraint unik (user_id, provider) dan (provider, provider_user_id).
  await assert.rejects(
    pool.query(
      `INSERT INTO user_auth_providers (user_id, provider, provider_user_id)
       VALUES (?, 'simat', ?)`,
      [dup.id, dupTargetNim]
    ),
    (error: unknown) =>
      typeof error === "object" &&
      error !== null &&
      (error as { code?: string }).code === "ER_DUP_ENTRY"
  );

  const oldUser = await findUserByEmail(oldEmail);
  assert.ok(oldUser);
  await assert.rejects(
    pool.query(
      `INSERT INTO user_auth_providers (user_id, provider, provider_user_id)
       VALUES (?, 'simat', ?)`,
      [oldUser.id, dupOtherSimatNim]
    ),
    (error: unknown) =>
      typeof error === "object" &&
      error !== null &&
      (error as { code?: string }).code === "ER_DUP_ENTRY"
  );

  // Request tetap dapat ditolak Tendik setelah konflik.
  const reject = await request(app)
    .post(`/api/tendik/tautan-simat/${insertedRequest.insertId}/tolak`)
    .set("Authorization", authHeader(tendikToken))
    .send({ alasan: "Akun sudah tertaut ke SIMAT lain" });
  assert.equal(reject.status, 200);
  assert.equal((await findRequestByNim(dupTargetNim))?.status, "REJECTED");
  assert.equal(await findProviderBySubject(dupTargetNim), null);
});

test("tidak ada password atau token SIMAT yang tersimpan pada tabel tautan", async () => {
  const [requestRows] = await pool.query(
    "SELECT * FROM simat_link_requests WHERE provider_user_id IN (?, ?, ?, ?)",
    [oldNim, newNim, regNim, raceNim]
  );
  const [providerRows] = await pool.query(
    "SELECT * FROM user_auth_providers WHERE provider_user_id IN (?, ?, ?)",
    [oldNim, newNim, regNim]
  );

  const serialized = JSON.stringify({ requestRows, providerRows });
  assert.equal(serialized.includes(SIMAT_PASSWORD), false);
  assert.equal(serialized.includes("fake-access:"), false);
  assert.equal(serialized.includes("SimatPass"), false);

  // Kolom tabel tautan tidak memiliki field password/token.
  const [columns] = await pool.query(
    `SELECT COLUMN_NAME AS name
     FROM INFORMATION_SCHEMA.COLUMNS
     WHERE TABLE_SCHEMA = DATABASE()
       AND TABLE_NAME IN ('user_auth_providers', 'simat_link_requests')`
  );
  const columnNames = (columns as { name: string }[]).map((column) =>
    column.name.toLowerCase()
  );
  assert.ok(columnNames.includes("provider"));
  assert.ok(columnNames.includes("provider_user_id"));
  assert.ok(columnNames.includes("linked_at"));
  assert.ok(columnNames.includes("last_verified_at"));
  assert.ok(columnNames.includes("verified_by"));
  assert.equal(columnNames.some((name) => name.includes("password")), false);
  assert.equal(columnNames.some((name) => name.includes("token")), false);
});

test("login SIMAT pada tautan persisten dengan NIM akun berbeda ditolak untuk peninjauan", async () => {
  fake.reset();
  fake.set(mismatchLinkedSimatNim, SIMAT_PASSWORD, {
    nama: "Nama SIMAT Beda NIM",
    email: mismatchLinkSimatEmail,
  });

  const res = await simatLogin(mismatchLinkedSimatNim);
  assert.equal(res.status, 403);
  assert.equal(res.body.token, undefined);
  assert.match(String(res.body.message), /NIM akun Repository tidak sesuai/i);

  const provider = await findProviderBySubject(mismatchLinkedSimatNim);
  assert.ok(provider);
  assert.notEqual(provider.user_id, 0);
  const local = await findMahasiswaByUserId(provider.user_id);
  assert.ok(local);
  assert.equal(local.nim, mismatchLinkedLocalNim);
});

test("permintaan PENDING kedua untuk akun yang sama tidak dibuat", async () => {
  fake.reset();
  fake.set(guardNewSimatNim, SIMAT_PASSWORD, {
    nama: "Nama SIMAT Guard Baru",
    email: guardEmail,
  });

  const res = await simatLogin(guardNewSimatNim);
  assert.equal(res.status, 403);
  assert.equal(res.body.token, undefined);
  assert.match(String(res.body.message), /peninjauan/i);

  assert.equal(await findRequestByNim(guardNewSimatNim), null);

  const guardUser = await findUserByEmail(guardEmail);
  assert.ok(guardUser);
  const [rows] = await pool.query(
    `SELECT COUNT(*) AS total
     FROM simat_link_requests
     WHERE provider = 'simat' AND target_user_id = ? AND status = 'PENDING'`,
    [guardUser.id]
  );
  assert.equal(Number((rows as { total: number }[])[0]?.total ?? 0), 1);
  assert.equal(
    (await findRequestByNim(guardExistingSimatNim))?.target_user_id,
    guardUser.id
  );
});

test("identitas akun tertaut SIMAT tidak dapat diubah; peminatan tetap dapat diperbarui", async () => {
  const mahasiswaId = await findMahasiswaIdByUserId(oldUserId);
  const beforeUser = await findUserByEmail(oldEmail);
  assert.ok(beforeUser);

  const basePayload = {
    nama: beforeUser.nama,
    email: oldEmail,
    nim: oldNim,
    programStudi: "Informatika",
    peminatan: oldPeminatan,
  };

  const changes: Array<Record<string, string>> = [
    { nama: "Nama Lokal Diubah" },
    { email: ownerEmail },
    { nim: ownerNim },
    { programStudi: "Sistem Informasi" },
  ];

  for (const change of changes) {
    const res = await request(app)
      .put(`/api/mahasiswa/${mahasiswaId}`)
      .set("Authorization", authHeader(tendikToken))
      .send({ ...basePayload, ...change });

    assert.equal(res.status, 409);
    assert.match(String(res.body.message), /tidak dapat diubah/i);
  }

  const afterRejectUser = await findUserByEmail(oldEmail);
  assert.ok(afterRejectUser);
  assert.equal(afterRejectUser.nama, beforeUser.nama);
  assert.equal(afterRejectUser.email, oldEmail);

  const afterRejectMahasiswa = await findMahasiswaByUserId(oldUserId);
  assert.ok(afterRejectMahasiswa);
  assert.equal(afterRejectMahasiswa.nim, oldNim);
  assert.equal(afterRejectMahasiswa.program_studi, "Informatika");
  assert.equal(afterRejectMahasiswa.peminatan, oldPeminatan);

  const allowed = await request(app)
    .put(`/api/mahasiswa/${mahasiswaId}`)
    .set("Authorization", authHeader(tendikToken))
    .send({ ...basePayload, peminatan: "Smart Agriculture" });

  assert.equal(allowed.status, 200);

  const afterAllowedUser = await findUserByEmail(oldEmail);
  assert.ok(afterAllowedUser);
  assert.equal(afterAllowedUser.nama, beforeUser.nama);
  const afterAllowedMahasiswa = await findMahasiswaByUserId(oldUserId);
  assert.ok(afterAllowedMahasiswa);
  assert.equal(afterAllowedMahasiswa.nim, oldNim);
  assert.equal(afterAllowedMahasiswa.program_studi, "Informatika");
  assert.equal(afterAllowedMahasiswa.peminatan, "Smart Agriculture");
});

test("update mahasiswa lokal yang gagal konflik tidak menyisakan perubahan parsial", async () => {
  const owner = await findUserByEmail(ownerEmail);
  assert.ok(owner);
  const mahasiswaId = await findMahasiswaIdByUserId(owner.id);

  const res = await request(app)
    .put(`/api/mahasiswa/${mahasiswaId}`)
    .set("Authorization", authHeader(tendikToken))
    .send({
      nama: "Nama Baru Setengah Jadi",
      email: oldEmail,
      nim: ownerNim,
      programStudi: "Informatika",
      peminatan: null,
    });

  assert.equal(res.status, 409);
  assert.match(String(res.body.message), /Email sudah digunakan/i);

  const ownerAfter = await findUserByEmail(ownerEmail);
  assert.ok(ownerAfter);
  assert.equal(ownerAfter.nama, "Pemilik Email");
  assert.equal(ownerAfter.email, ownerEmail);
  const mhsAfter = await findMahasiswaByUserId(owner.id);
  assert.ok(mhsAfter);
  assert.equal(mhsAfter.nim, ownerNim);
});

test("approval registrasi memakai request PENDING terbaru dan prodi snapshot SIMAT", async () => {
  const wrongNim = await request(app)
    .post(`/api/tendik/registrasi/${dedupRegUserId}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({ nim: dedupPendingNimOld, programStudi: "Prodi Body" });

  assert.equal(wrongNim.status, 409);
  assert.match(String(wrongNim.body.message), /identitas SIMAT/i);

  const stillPending = await findUserByEmail(dedupRegEmail);
  assert.ok(stillPending);
  assert.equal(stillPending.status, "PENDING_VERIFICATION");

  const approve = await request(app)
    .post(`/api/tendik/registrasi/${dedupRegUserId}/setujui`)
    .set("Authorization", authHeader(tendikToken))
    .send({ nim: dedupPendingNimNew, programStudi: "Prodi Body" });

  assert.equal(approve.status, 200);
  assert.equal(approve.body.data.programStudi, "Prodi Snapshot Terbaru");

  const active = await findUserByEmail(dedupRegEmail);
  assert.ok(active);
  assert.equal(active.status, "ACTIVE");
  assert.equal(active.claim_program_studi, "Prodi Snapshot Terbaru");

  const mahasiswaRow = await findMahasiswaByUserId(dedupRegUserId);
  assert.ok(mahasiswaRow);
  assert.equal(mahasiswaRow.nim, dedupPendingNimNew);
  assert.equal(mahasiswaRow.program_studi, "Prodi Snapshot Terbaru");

  const provider = await findProviderBySubject(dedupPendingNimNew);
  assert.ok(provider);
  assert.equal(provider.user_id, dedupRegUserId);

  const latestRequest = await findRequestByNim(dedupPendingNimNew);
  assert.ok(latestRequest);
  assert.equal(latestRequest.status, "APPROVED");
  assert.equal(latestRequest.reviewed_by, tendikId);

  const olderRequest = await findRequestByNim(dedupPendingNimOld);
  assert.ok(olderRequest);
  assert.equal(olderRequest.status, "PENDING");
});
