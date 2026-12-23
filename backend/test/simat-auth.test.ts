import test, { after, before } from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import request from "supertest";
import bcrypt from "bcrypt";
import type express from "express";

import type { SimatClient, SimatProfile } from "../src/services/simat/types.js";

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

const INFORMATIKA = "INFORMATIKA-MOCK";
const SIMAT_PASSWORD = "SimatPass#123";

interface InsertResult {
  insertId: number;
  affectedRows: number;
}

interface UserRow {
  id: number;
  nama: string;
  email: string;
  password: string;
  role: "mahasiswa" | "kaprodi" | "tendik";
  status: "ACTIVE" | "PENDING_VERIFICATION" | "REJECTED";
  claim_nim: string | null;
  claim_program_studi: string | null;
  reject_reason: string | null;
}

interface MahasiswaRow {
  id: number;
  nim: string;
  program_studi: string;
}

class FakeSimatClient implements SimatClient {
  private readonly accounts = new Map<
    string,
    { password: string; profile: SimatProfile }
  >();

  failUnavailable = false;

  /** Meniru kondisi nyata: token valid, tetapi `GET /v1/saya` masih 403. */
  failProfileForbidden = false;

  reset(): void {
    this.accounts.clear();
    this.failUnavailable = false;
    this.failProfileForbidden = false;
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
        nama: "Mahasiswa Fiktif",
        email: `fiktif-${nim}@example.test`,
        prodi: INFORMATIKA,
        status: "aktif",
        type: "mhs",
        ...overrides,
      },
    });
  }

  async requestToken(nim: string, password: string) {
    if (this.failUnavailable) {
      throw new SimatError("unavailable", 503, "Layanan SIMAT sedang tidak tersedia. Coba lagi nanti.");
    }

    const akun = this.accounts.get(nim.trim());

    if (!akun || akun.password !== password) {
      throw new SimatError("invalid_credentials", 401, "NIM atau password SIMAT salah.");
    }

    return { accessToken: `fake-access:${nim.trim()}` };
  }

  async fetchProfile(accessToken: string): Promise<SimatProfile> {
    if (!accessToken.startsWith("fake-access:")) {
      throw new SimatError("invalid_credentials", 401, "Sesi SIMAT tidak valid. Silakan coba lagi.");
    }

    const nim = accessToken.slice("fake-access:".length);
    const akun = this.accounts.get(nim);

    if (!akun) {
      throw new SimatError("invalid_credentials", 401, "Sesi SIMAT tidak valid. Silakan coba lagi.");
    }

    if (this.failProfileForbidden) {
      throw new SimatError(
        "forbidden",
        403,
        "Akses ke profil SIMAT ditolak. Hubungi pengelola SIMAT.",
        "origin=api api_status=403"
      );
    }

    return akun.profile;
  }
}

let SimatError: typeof import("../src/services/simat/types.js").SimatError;

let app: express.Express;
let pool: {
  query: (sql: string, values?: unknown[]) => Promise<[unknown, unknown]>;
  end: () => Promise<void>;
};
let fake: FakeSimatClient;

const suffix = crypto.randomBytes(6).toString("hex");
const localPassword = "LocalPass123!";

const baseNim = crypto.randomInt(100_000_000, 800_000_000);
const activeNim = String(baseNim + 1);
const pendingNim = String(baseNim + 2);
const conflictNim = String(baseNim + 3);
const rejectedNim = String(baseNim + 4);
const newNim = String(baseNim + 5);
const wrongPassNim = String(baseNim + 6);
const nonInformatikaNim = String(baseNim + 7);
const inactiveNim = String(baseNim + 8);
const mismatchNim = String(baseNim + 9);
const unavailableNim = String(baseNim + 10);
const conflictSimatNim = String(baseNim + 11);
const profileBlockedNim = String(baseNim + 12);

function email(tag: string): string {
  return `simat-${tag}-${suffix}@example.test`;
}

const activeLocalEmail = email("aktif-lokal");
const activeSimatEmail = email("aktif-simat");
const pendingEmail = email("pending");
const pendingSimatEmail = email("pending-simat");
const conflictEmail = email("konflik");
const rejectedEmail = email("rejected");

const allEmails = [
  activeLocalEmail,
  activeSimatEmail,
  pendingEmail,
  pendingSimatEmail,
  conflictEmail,
  rejectedEmail,
  email("baru"),
  `fiktif-${wrongPassNim}@example.test`,
  `fiktif-${nonInformatikaNim}@example.test`,
  `fiktif-${inactiveNim}@example.test`,
  `fiktif-${mismatchNim}@example.test`,
  `fiktif-${unavailableNim}@example.test`,
  email("profil-gagal"),
];

const allNims = [
  activeNim,
  pendingNim,
  conflictNim,
  conflictSimatNim,
  rejectedNim,
  newNim,
  wrongPassNim,
  nonInformatikaNim,
  inactiveNim,
  mismatchNim,
  unavailableNim,
  profileBlockedNim,
];

function simatLogin(nim: string, password: string) {
  return request(app).post("/api/auth/simat/login").send({ nim, password });
}

async function findUserByEmail(target: string): Promise<UserRow | null> {
  const [rows] = await pool.query(
    `SELECT id, nama, email, password, role, status, claim_nim,
            claim_program_studi, reject_reason
     FROM users
     WHERE email = ?
     LIMIT 1`,
    [target]
  );

  return (rows as UserRow[])[0] ?? null;
}

async function findUserByClaimNim(target: string): Promise<UserRow | null> {
  const [rows] = await pool.query(
    `SELECT id, nama, email, password, role, status, claim_nim,
            claim_program_studi, reject_reason
     FROM users
     WHERE claim_nim = ?
     LIMIT 1`,
    [target]
  );

  return (rows as UserRow[])[0] ?? null;
}

async function countUsersByClaimNim(target: string): Promise<number> {
  const [rows] = await pool.query(
    "SELECT COUNT(*) AS total FROM users WHERE claim_nim = ?",
    [target]
  );

  return Number((rows as { total: number }[])[0]?.total ?? 0);
}

async function findMahasiswaByNim(
  target: string
): Promise<MahasiswaRow | null> {
  const [rows] = await pool.query(
    "SELECT id, nim, program_studi FROM mahasiswa WHERE nim = ? LIMIT 1",
    [target]
  );

  return (rows as MahasiswaRow[])[0] ?? null;
}

async function createActiveStudent(
  tag: string,
  nimValue: string
): Promise<number> {
  const passwordHash = await bcrypt.hash(localPassword, 4);
  const targetEmail = email(tag);

  const [inserted] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status) VALUES (?, ?, ?, 'mahasiswa', 'ACTIVE')",
    [`Mahasiswa ${tag}`, targetEmail, passwordHash]
  )) as [InsertResult, unknown];

  await pool.query(
    "INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan) VALUES (?, ?, ?, NULL)",
    [inserted.insertId, nimValue, "Informatika"]
  );

  return inserted.insertId;
}

before(async () => {
  app = (await import("../src/app.js")).default;
  const dbModule = await import("../src/db/index.js");
  const typesModule = await import("../src/services/simat/types.js");
  const providerModule = await import("../src/services/simat/provider.js");

  pool = dbModule.pool as unknown as typeof pool;
  SimatError = typesModule.SimatError;

  fake = new FakeSimatClient();
  providerModule.setSimatClientForTesting(fake);

  await createActiveStudent("aktif-lokal", activeNim);

  const conflictPasswordHash = await bcrypt.hash(localPassword, 4);
  const [conflictInsert] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status) VALUES (?, ?, ?, 'mahasiswa', 'ACTIVE')",
    ["Mahasiswa Konflik", conflictEmail, conflictPasswordHash]
  )) as [InsertResult, unknown];

  await pool.query(
    "INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan) VALUES (?, ?, ?, NULL)",
    [conflictInsert.insertId, conflictNim, "Informatika"]
  );

  await pool.query(
    `INSERT INTO users
       (nama, email, password, role, status, claim_nim, claim_program_studi)
     VALUES (?, ?, ?, 'mahasiswa', 'PENDING_VERIFICATION', ?, ?)`,
    [
      "Mahasiswa Pending",
      pendingEmail,
      await bcrypt.hash(localPassword, 4),
      pendingNim,
      "Informatika",
    ]
  );

  const [rejectedUserInsert] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status, reject_reason) VALUES (?, ?, ?, 'mahasiswa', 'REJECTED', ?)",
    [
      "Mahasiswa Ditolak",
      rejectedEmail,
      await bcrypt.hash(localPassword, 4),
      "Data tidak sesuai arsip",
    ]
  )) as [InsertResult, unknown];

  await pool.query(
    "INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan) VALUES (?, ?, ?, NULL)",
    [rejectedUserInsert.insertId, rejectedNim, "Informatika"]
  );
});

after(async () => {
  try {
    if (pool) {
      const placeholders = allNims.map(() => "?").join(",");
      const emailPlaceholders = allEmails.map(() => "?").join(",");

      await pool.query(
        `DELETE FROM simat_link_requests WHERE provider_user_id IN (${placeholders})`,
        allNims
      );
      await pool.query(
        `DELETE FROM user_auth_providers WHERE provider_user_id IN (${placeholders})`,
        allNims
      );
      await pool.query(
        `DELETE FROM mahasiswa WHERE nim IN (${placeholders})`,
        allNims
      );
      await pool.query(
        `DELETE FROM users WHERE email IN (${emailPlaceholders}) OR claim_nim IN (${placeholders})`,
        [...allEmails, ...allNims]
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

test("endpoint konfigurasi menandai SIMAT siap tanpa membocorkan detail", async () => {
  const res = await request(app).get("/api/auth/simat/config");

  assert.equal(res.status, 200);
  assert.equal(res.body.enabled, true);
  assert.equal(res.body.prodiConfigured, true);
  assert.equal(res.body.mode, "mock");
  assert.equal(res.body.baseUrl, undefined);
  assert.equal(res.body.prodiInformatika, undefined);
});

test("validasi body menolak NIM/password yang tidak sesuai format", async () => {
  const res = await request(app)
    .post("/api/auth/simat/login")
    .send({ nim: "abc", password: "" });

  assert.equal(res.status, 400);
  assert.ok(Array.isArray(res.body.errors));
});

test("kredensial SIMAT salah ditolak 401 tanpa token", async () => {
  fake.reset();
  fake.set(wrongPassNim, SIMAT_PASSWORD);

  const res = await simatLogin(wrongPassNim, "PasswordSalah");

  assert.equal(res.status, 401);
  assert.equal(res.body.token, undefined);
  assert.doesNotMatch(String(res.body.message), /PasswordSalah/);
});

test("mahasiswa prodi non-Informatika ditolak dan tidak dibuatkan akun", async () => {
  fake.reset();
  fake.set(nonInformatikaNim, SIMAT_PASSWORD, {
    prodi: "SISTEM-INFORMASI-MOCK",
    email: email("non-informatika"),
  });

  const res = await simatLogin(nonInformatikaNim, SIMAT_PASSWORD);

  assert.equal(res.status, 403);
  assert.match(String(res.body.message), /Informatika/i);
  assert.equal(res.body.token, undefined);
  assert.equal(await countUsersByClaimNim(nonInformatikaNim), 0);
});

test("status akademik nonaktif ditolak", async () => {
  fake.reset();
  fake.set(inactiveNim, SIMAT_PASSWORD, { status: "nonaktif" });

  const res = await simatLogin(inactiveNim, SIMAT_PASSWORD);

  assert.equal(res.status, 403);
  assert.match(String(res.body.message), /status akademik/i);
  assert.equal(res.body.token, undefined);
});

test("akun SIMAT bertipe bukan mahasiswa ditolak", async () => {
  fake.reset();
  fake.set(unavailableNim, SIMAT_PASSWORD, { type: "dosen" });

  const res = await simatLogin(unavailableNim, SIMAT_PASSWORD);

  assert.equal(res.status, 403);
  assert.match(String(res.body.message), /bukan akun mahasiswa/i);
});

test("NIM pada profil SIMAT yang tidak cocok ditolak", async () => {
  fake.reset();
  fake.set(mismatchNim, SIMAT_PASSWORD, { nim: String(baseNim + 99) });

  const res = await simatLogin(mismatchNim, SIMAT_PASSWORD);

  assert.equal(res.status, 502);
  assert.equal(
    res.body.message,
    "Identitas pengguna tidak dapat diverifikasi melalui UNIRA."
  );
  assert.equal(res.body.token, undefined);
});

test("token diperoleh tetapi profil gagal tidak menerbitkan sesi Repository", async () => {
  fake.reset();
  fake.set(profileBlockedNim, SIMAT_PASSWORD, {
    email: email("profil-gagal"),
  });
  // Kondisi nyata saat ini: POST /v1/token sukses, GET /v1/saya 403.
  fake.failProfileForbidden = true;

  const res = await simatLogin(profileBlockedNim, SIMAT_PASSWORD);

  assert.equal(res.status, 424);
  assert.equal(
    res.body.message,
    "Autentikasi SIMAT berhasil, tetapi profil mahasiswa belum dapat diverifikasi."
  );
  assert.equal(res.body.token, undefined);
  assert.equal(res.body.user, undefined);
  // Tidak ada akun/klaim maupun baris mahasiswa yang dibuat tanpa verifikasi.
  assert.equal(await countUsersByClaimNim(profileBlockedNim), 0);
  assert.equal(await findMahasiswaByNim(profileBlockedNim), null);
});

test("mahasiswa aktif lama tidak ditautkan otomatis; dibuat permintaan penautan Tendik", async () => {
  fake.reset();
  fake.set(activeNim, SIMAT_PASSWORD, { email: activeSimatEmail });

  const res = await simatLogin(activeNim, SIMAT_PASSWORD);

  assert.equal(res.status, 202);
  assert.equal(res.body.pending, true);
  assert.equal(res.body.token, undefined);
  assert.match(String(res.body.message), /penautan akun/i);
  assert.match(String(res.body.message), /Tendik/i);

  const [activeUserRows] = await pool.query(
    "SELECT id FROM users WHERE email = ? LIMIT 1",
    [activeLocalEmail]
  );
  const activeUserId = Number(
    (activeUserRows as { id: number }[])[0]?.id ?? 0
  );
  assert.ok(activeUserId > 0);

  const [requestRows] = await pool.query(
    `SELECT target_user_id, provider, provider_user_id, status, is_new_account
     FROM simat_link_requests
     WHERE provider = 'simat' AND provider_user_id = ?
     LIMIT 1`,
    [activeNim]
  );
  const linkRequest = (
    requestRows as {
      target_user_id: number | null;
      provider: string;
      provider_user_id: string;
      status: string;
      is_new_account: number | boolean;
    }[]
  )[0];

  assert.ok(linkRequest);
  assert.equal(linkRequest.target_user_id, activeUserId);
  assert.equal(linkRequest.provider, "simat");
  assert.equal(linkRequest.provider_user_id, activeNim);
  assert.equal(linkRequest.status, "PENDING");
  assert.equal(Boolean(linkRequest.is_new_account), false);

  const [providerRows] = await pool.query(
    `SELECT id FROM user_auth_providers
     WHERE provider = 'simat' AND provider_user_id = ?
     LIMIT 1`,
    [activeNim]
  );
  assert.equal((providerRows as unknown[]).length, 0);
  assert.equal(JSON.stringify(res.body).includes("fake-access:"), false);

  // Login lokal tetap berfungsi selama permintaan penautan menunggu Tendik.
  const local = await request(app).post("/api/auth/login").send({
    email: activeLocalEmail,
    password: localPassword,
    role: "mahasiswa",
  });

  assert.equal(local.status, 200);
  assert.ok(local.body.token);
});

test("email SIMAT milik akun lain tidak menautkan akun lama secara otomatis", async () => {
  fake.reset();
  fake.set(activeNim, SIMAT_PASSWORD, { email: conflictEmail });

  const res = await simatLogin(activeNim, SIMAT_PASSWORD);

  assert.equal(res.status, 403);
  assert.equal(res.body.token, undefined);
  assert.match(String(res.body.message), /peninjauan/i);
});

test("akun lama yang ditolak tidak dapat login melalui SIMAT", async () => {
  fake.reset();
  fake.set(rejectedNim, SIMAT_PASSWORD);

  const res = await simatLogin(rejectedNim, SIMAT_PASSWORD);

  assert.equal(res.status, 403);
  assert.match(String(res.body.message), /ditolak oleh Tendik/i);
  assert.equal(res.body.token, undefined);
});

test("mahasiswa baru dibuat sebagai PENDING tanpa duplikasi dan tanpa sesi", async () => {
  fake.reset();
  fake.set(newNim, SIMAT_PASSWORD, { email: email("baru") });

  const first = await simatLogin(newNim, SIMAT_PASSWORD);

  assert.equal(first.status, 202);
  assert.equal(first.body.pending, true);
  assert.equal(first.body.token, undefined);
  assert.match(String(first.body.message), /menunggu verifikasi Tendik/i);

  const created = await findUserByClaimNim(newNim);
  assert.ok(created);
  assert.equal(created.role, "mahasiswa");
  assert.equal(created.status, "PENDING_VERIFICATION");
  assert.equal(created.claim_nim, newNim);
  assert.equal(created.claim_program_studi, "Informatika");
  assert.notEqual(created.password, SIMAT_PASSWORD);
  assert.match(created.password, /^\$2[aby]\$/);
  assert.equal(await findMahasiswaByNim(newNim), null);

  const second = await simatLogin(newNim, SIMAT_PASSWORD);
  assert.equal(second.status, 202);
  assert.equal(await countUsersByClaimNim(newNim), 1);
});

test("klaim PENDING dengan NIM sama tetapi email berbeda masuk peninjauan", async () => {
  fake.reset();
  fake.set(pendingNim, SIMAT_PASSWORD, { email: pendingSimatEmail });

  const res = await simatLogin(pendingNim, SIMAT_PASSWORD);

  assert.equal(res.status, 403);
  assert.equal(res.body.token, undefined);
  assert.match(String(res.body.message), /peninjauan/i);
  assert.equal(await countUsersByClaimNim(pendingNim), 1);
});

test("klaim PENDING dengan NIM dan email sama tetap menunggu verifikasi", async () => {
  fake.reset();
  fake.set(pendingNim, SIMAT_PASSWORD, { email: pendingEmail });

  const res = await simatLogin(pendingNim, SIMAT_PASSWORD);

  assert.equal(res.status, 202);
  assert.equal(res.body.token, undefined);
  assert.match(String(res.body.message), /menunggu verifikasi Tendik/i);
  assert.equal(await countUsersByClaimNim(pendingNim), 1);
});

test("email SIMAT yang sudah dipakai akun lain tidak dihubungkan otomatis", async () => {
  fake.reset();
  fake.set(conflictSimatNim, SIMAT_PASSWORD, { email: conflictEmail });

  const res = await simatLogin(conflictSimatNim, SIMAT_PASSWORD);

  assert.equal(res.status, 403);
  assert.match(String(res.body.message), /peninjauan/i);
  assert.equal(res.body.token, undefined);
  assert.equal(await countUsersByClaimNim(conflictSimatNim), 0);
});

test("SIMAT tidak tersedia menghasilkan 503 yang jelas", async () => {
  fake.reset();
  fake.failUnavailable = true;

  const res = await simatLogin(activeNim, SIMAT_PASSWORD);

  assert.equal(res.status, 503);
  assert.match(String(res.body.message), /tidak tersedia/i);
  assert.equal(res.body.token, undefined);
});

test("login SIMAT nonaktif menghasilkan 503", async () => {
  const previous = process.env.SIMAT_ENABLED;
  process.env.SIMAT_ENABLED = "false";

  try {
    const res = await simatLogin(activeNim, SIMAT_PASSWORD);
    assert.equal(res.status, 503);
    assert.match(String(res.body.message), /belum diaktifkan/i);
  } finally {
    process.env.SIMAT_ENABLED = previous;
  }
});

test("kode prodi yang belum dikonfigurasi menolak login", async () => {
  const previous = process.env.SIMAT_PRODI_INFORMATIKA;
  process.env.SIMAT_PRODI_INFORMATIKA = "";

  try {
    const res = await simatLogin(activeNim, SIMAT_PASSWORD);
    assert.equal(res.status, 503);
    assert.match(String(res.body.message), /belum dikonfigurasi/i);
  } finally {
    process.env.SIMAT_PRODI_INFORMATIKA = previous;
  }
});

test("tipe akun yang belum dikonfigurasi menonaktifkan login (fail-closed)", async () => {
  const previous = process.env.SIMAT_EXPECTED_TYPE;
  process.env.SIMAT_EXPECTED_TYPE = "";

  try {
    fake.reset();
    fake.set(activeNim, SIMAT_PASSWORD);

    const res = await simatLogin(activeNim, SIMAT_PASSWORD);
    assert.equal(res.status, 503);
    assert.match(String(res.body.message), /tipe akun/i);
    assert.equal(res.body.token, undefined);

    const config = await request(app).get("/api/auth/simat/config");
    assert.equal(config.status, 200);
    assert.equal(config.body.enabled, false);
  } finally {
    process.env.SIMAT_EXPECTED_TYPE = previous;
  }
});

test("daftar status kosong menolak login dan menonaktifkan endpoint config", async () => {
  const previous = process.env.SIMAT_ALLOWED_STATUS;
  process.env.SIMAT_ALLOWED_STATUS = "";

  try {
    const res = await simatLogin(activeNim, SIMAT_PASSWORD);
    assert.equal(res.status, 503);
    assert.match(String(res.body.message), /status akademik/i);
    assert.equal(res.body.token, undefined);

    const config = await request(app).get("/api/auth/simat/config");
    assert.equal(config.status, 200);
    assert.equal(config.body.enabled, false);
    assert.equal(config.body.prodiConfigured, true);
  } finally {
    process.env.SIMAT_ALLOWED_STATUS = previous;
  }
});

test("password SIMAT tidak tersimpan sebagai plaintext", async () => {
  const created = await findUserByClaimNim(newNim);

  assert.ok(created);
  assert.notEqual(created.password, SIMAT_PASSWORD);
  assert.doesNotMatch(created.password, /SimatPass/);
});
