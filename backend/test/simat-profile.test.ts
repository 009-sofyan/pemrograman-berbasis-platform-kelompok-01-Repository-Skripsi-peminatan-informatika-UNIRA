import test, { after, before } from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import request from "supertest";
import jwt from "jsonwebtoken";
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
process.env.SIMAT_PHOTO_BASE_URL = "";

const INFORMATIKA = "INFORMATIKA-MOCK";
const SIMAT_PASSWORD = "SimatPass#123";
const LOCAL_PASSWORD = "LocalPass123!";

interface InsertResult {
  insertId: number;
  affectedRows: number;
}

class FakeSimatClient implements SimatClient {
  private readonly accounts = new Map<
    string,
    { password: string; profile: SimatProfile }
  >();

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
const randomDigits = crypto.randomInt(100_000, 999_999);

const localNim = `2026${randomDigits}`;
const simatNim = `2026${randomDigits + 1}`;
const photoNim = `2026${randomDigits + 2}`;

const localEmail = `profil-lokal-${suffix}@example.test`;
const simatAccountEmail = `profil-simat-akun-${suffix}@example.test`;
const simatEmail = `profil-simat-${suffix}@example.test`;
const photoAccountEmail = `profil-foto-akun-${suffix}@example.test`;
const photoEmail = `profil-foto-${suffix}@example.test`;
const tendikEmail = `profil-tendik-${suffix}@example.test`;
const kaprodiEmail = `profil-kaprodi-${suffix}@example.test`;

const localAvatar = `/uploads/avatars/profil-lokal-${suffix}.png`;
const manualAvatar = `/uploads/avatars/profil-manual-${suffix}.png`;
const simatPhoto = `/foto/mahasiswa-${suffix}.jpg`;

const allEmails = [
  localEmail,
  simatAccountEmail,
  simatEmail,
  photoAccountEmail,
  photoEmail,
  tendikEmail,
  kaprodiEmail,
];
const allNims = [localNim, simatNim, photoNim];

async function createMahasiswa(
  nim: string,
  email: string,
  peminatan: string | null,
  avatarUrl: string | null
): Promise<number> {
  const [inserted] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status, avatar_url) VALUES (?, ?, ?, 'mahasiswa', 'ACTIVE', ?)",
    [
      `Mahasiswa ${nim}`,
      email,
      await bcrypt.hash(LOCAL_PASSWORD, 4),
      avatarUrl,
    ]
  )) as [InsertResult, unknown];

  await pool.query(
    "INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan) VALUES (?, ?, ?, ?)",
    [inserted.insertId, nim, "Informatika", peminatan]
  );

  return inserted.insertId;
}

async function createTendik(): Promise<number> {
  const [inserted] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status) VALUES (?, ?, ?, 'tendik', 'ACTIVE')",
    ["Tendik Fiktif", tendikEmail, await bcrypt.hash(LOCAL_PASSWORD, 4)]
  )) as [InsertResult, unknown];

  return inserted.insertId;
}

async function createKaprodi(): Promise<number> {
  const [inserted] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status) VALUES (?, ?, ?, 'kaprodi', 'ACTIVE')",
    ["Kaprodi Fiktif", kaprodiEmail, await bcrypt.hash(LOCAL_PASSWORD, 4)]
  )) as [InsertResult, unknown];

  return inserted.insertId;
}

function simatLogin(nim: string, password = SIMAT_PASSWORD) {
  return request(app).post("/api/auth/simat/login").send({ nim, password });
}

function localLogin(
  email: string,
  role: "mahasiswa" | "kaprodi" | "tendik"
) {
  return request(app).post("/api/auth/login").send({
    email,
    password: LOCAL_PASSWORD,
    role,
  });
}

async function me(token: string) {
  return request(app)
    .get("/api/auth/me")
    .set("Authorization", `Bearer ${token}`);
}

async function findAvatarRow(email: string): Promise<{ avatar_url: string | null } | null> {
  const [rows] = await pool.query(
    "SELECT avatar_url FROM users WHERE email = ? LIMIT 1",
    [email]
  );

  return (rows as { avatar_url: string | null }[])[0] ?? null;
}

before(async () => {
  app = (await import("../src/app.js")).default;
  const dbModule = await import("../src/db/index.js");
  const providerModule = await import("../src/services/simat/provider.js");

  pool = dbModule.pool as unknown as typeof pool;
  fake = new FakeSimatClient();
  providerModule.setSimatClientForTesting(fake);

  await createMahasiswa(
    localNim,
    localEmail,
    "Business Intelligence",
    localAvatar
  );
  const simatUserId = await createMahasiswa(
    simatNim,
    simatAccountEmail,
    "Smart Agriculture",
    null
  );
  const photoUserId = await createMahasiswa(photoNim, photoAccountEmail, null, null);
  const tendikId = await createTendik();
  await createKaprodi();

  // Tautan SIMAT dianggap sudah disetujui Tendik sebelumnya. Pengujian alur
  // persetujuan penautan ada di simat-link.test.ts.
  await pool.query(
    `INSERT INTO user_auth_providers
       (user_id, provider, provider_user_id, linked_at, last_verified_at, verified_by)
     VALUES (?, 'simat', ?, NOW(), NOW(), ?), (?, 'simat', ?, NOW(), NOW(), ?)`,
    [simatUserId, simatNim, tendikId, photoUserId, photoNim, tendikId]
  );
});

after(async () => {
  try {
    if (pool) {
      const nimPlaceholders = allNims.map(() => "?").join(",");
      const emailPlaceholders = allEmails.map(() => "?").join(",");

      await pool.query(
        `DELETE FROM user_auth_providers WHERE provider_user_id IN (${nimPlaceholders})`,
        allNims
      );
      await pool.query(
        `DELETE FROM mahasiswa WHERE nim IN (${nimPlaceholders})`,
        allNims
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

test("profil akun lokal memuat data Repository dan authProvider local", async () => {
  const login = await localLogin(localEmail, "mahasiswa");
  assert.equal(login.status, 200);

  const user = login.body.user;
  assert.equal(user.email, localEmail);
  assert.equal(user.accountEmail, localEmail);
  assert.equal(user.role, "mahasiswa");
  assert.equal(user.nim, localNim);
  assert.equal(user.programStudi, "Informatika");
  assert.equal(user.angkatan, "2026");
  assert.equal(user.statusAkademik, null);
  assert.equal(user.peminatan, "Business Intelligence");
  assert.equal(user.avatarUrl, localAvatar);
  assert.equal(user.avatarSource, "local");
  assert.equal(user.simatPhotoUrl, null);
  assert.equal(user.authProvider, "local");
  assert.equal(user.simatVerified, false);
  assert.equal(user.identityLocked, false);

  const profile = await me(String(login.body.token));
  assert.equal(profile.status, 200);
  assert.deepEqual(profile.body.user, user);
});

test("profil SIMAT memakai identitas terverifikasi dan peminatan Repository", async () => {
  fake.set(simatNim, SIMAT_PASSWORD, {
    nama: "Nama SIMAT Terverifikasi",
    email: simatEmail,
    status: "aktif",
    thumbnail: simatPhoto,
  });

  const login = await simatLogin(simatNim);
  assert.equal(login.status, 200);

  const user = login.body.user;
  assert.equal(user.nama, "Nama SIMAT Terverifikasi");
  assert.equal(user.email, simatEmail);
  assert.equal(user.accountEmail, simatAccountEmail);
  assert.equal(user.nim, simatNim);
  assert.equal(user.programStudi, "Informatika");
  assert.equal(user.angkatan, "2026");
  assert.equal(user.statusAkademik, "aktif");
  // Peminatan tetap dari database Repository, bukan dari SIMAT.
  assert.equal(user.peminatan, "Smart Agriculture");
  assert.equal(user.authProvider, "simat");
  assert.equal(user.simatVerified, true);
  assert.equal(user.identityLocked, true);
  // Foto SIMAT nonaktif secara default.
  assert.equal(user.avatarUrl, null);
  assert.equal(user.avatarSource, null);
  assert.equal(user.simatPhotoUrl, null);

  const profile = await me(String(login.body.token));
  assert.equal(profile.status, 200);
  assert.equal(profile.body.user.nama, "Nama SIMAT Terverifikasi");
  assert.equal(profile.body.user.nim, simatNim);
  assert.equal(profile.body.user.statusAkademik, "aktif");
  assert.equal(profile.body.user.peminatan, "Smart Agriculture");
  assert.equal(profile.body.user.simatVerified, true);

  const serialized = JSON.stringify(profile.body);
  assert.equal(serialized.includes("fake-access:"), false);
  assert.equal(serialized.includes(SIMAT_PASSWORD), false);
  assert.equal(profile.body.user.password, undefined);
  assert.equal(profile.body.user.token, undefined);
});

test("foto SIMAT dipakai hanya bila diizinkan dan tidak menimpa foto manual", async () => {
  const previousEnabled = process.env.SIMAT_PHOTO_ENABLED;
  const previousBase = process.env.SIMAT_PHOTO_BASE_URL;

  process.env.SIMAT_PHOTO_ENABLED = "true";
  process.env.SIMAT_PHOTO_BASE_URL = "https://photos.example.test";

  try {
    fake.set(photoNim, SIMAT_PASSWORD, {
      nama: "Mahasiswa Foto SIMAT",
      email: photoEmail,
      thumbnail: simatPhoto,
    });

    const login = await simatLogin(photoNim);
    assert.equal(login.status, 200);
    assert.match(
      String(login.body.user.simatPhotoUrl),
      /^\/api\/auth\/simat\/photo\?t=/
    );
    // URL proxy tidak boleh membocorkan host foto SIMAT.
    assert.equal(
      String(login.body.user.simatPhotoUrl).includes("photos.example.test"),
      false
    );
    assert.equal(login.body.user.avatarUrl, login.body.user.simatPhotoUrl);
    assert.equal(login.body.user.avatarSource, "simat");

    // Simulasikan pengguna mengunggah foto manual setelah login SIMAT.
    await pool.query("UPDATE users SET avatar_url = ? WHERE email = ?", [
      manualAvatar,
      photoAccountEmail,
    ]);

    const profile = await me(String(login.body.token));
    assert.equal(profile.status, 200);
    assert.equal(profile.body.user.avatarUrl, manualAvatar);
    assert.equal(profile.body.user.avatarSource, "local");
    assert.match(
      String(profile.body.user.simatPhotoUrl),
      /^\/api\/auth\/simat\/photo\?t=/
    );

    // Login SIMAT ulang tidak boleh menimpa foto manual di database.
    const secondLogin = await simatLogin(photoNim);
    assert.equal(secondLogin.status, 200);
    assert.equal(secondLogin.body.user.avatarUrl, manualAvatar);
    assert.equal(secondLogin.body.user.avatarSource, "local");
    assert.equal((await findAvatarRow(photoAccountEmail))?.avatar_url, manualAvatar);
  } finally {
    process.env.SIMAT_PHOTO_ENABLED = previousEnabled;
    process.env.SIMAT_PHOTO_BASE_URL = previousBase;
  }
});

test("path foto SIMAT yang tidak aman tidak ditampilkan", async () => {
  const previousEnabled = process.env.SIMAT_PHOTO_ENABLED;
  const previousBase = process.env.SIMAT_PHOTO_BASE_URL;

  process.env.SIMAT_PHOTO_ENABLED = "true";
  process.env.SIMAT_PHOTO_BASE_URL = "https://photos.example.test";

  try {
    fake.set(photoNim, SIMAT_PASSWORD, {
      nama: "Mahasiswa Foto SIMAT",
      email: photoEmail,
      thumbnail: "https://evil.example/foto.jpg",
    });

    const login = await simatLogin(photoNim);
    assert.equal(login.status, 200);
    assert.equal(login.body.user.simatPhotoUrl, null);
    assert.equal(login.body.user.avatarUrl, manualAvatar);
  } finally {
    process.env.SIMAT_PHOTO_ENABLED = previousEnabled;
    process.env.SIMAT_PHOTO_BASE_URL = previousBase;
  }
});

test("profil Tendik tetap lokal dan tidak memiliki data akademik", async () => {
  const login = await localLogin(tendikEmail, "tendik");
  assert.equal(login.status, 200);

  const user = login.body.user;
  assert.equal(user.role, "tendik");
  assert.equal(user.authProvider, "local");
  assert.equal(user.simatVerified, false);
  assert.equal(user.nim, null);
  assert.equal(user.programStudi, null);
  assert.equal(user.angkatan, null);
  assert.equal(user.statusAkademik, null);
  assert.equal(user.peminatan, null);

  const profile = await me(String(login.body.token));
  assert.equal(profile.status, 200);
  assert.equal(profile.body.user.role, "tendik");
});

test("profil Kaprodi tetap lokal dan tidak memiliki data akademik", async () => {
  const login = await localLogin(kaprodiEmail, "kaprodi");
  assert.equal(login.status, 200);
  assert.ok(login.body.token);

  const user = login.body.user;
  assert.equal(user.role, "kaprodi");
  assert.equal(user.authProvider, "local");
  assert.equal(user.simatVerified, false);
  assert.equal(user.nim, null);
  assert.equal(user.programStudi, null);
  assert.equal(user.angkatan, null);
  assert.equal(user.statusAkademik, null);
  assert.equal(user.peminatan, null);

  const profile = await me(String(login.body.token));
  assert.equal(profile.status, 200);
  assert.equal(profile.body.user.role, "kaprodi");
  assert.equal(profile.body.user.authProvider, "local");
});

test("klaim SIMAT rusak pada token ditolak", async () => {
  const [rows] = await pool.query("SELECT id FROM users WHERE email = ?", [
    localEmail,
  ]);
  const userId = Number((rows as { id: number }[])[0]?.id);

  const malformed = jwt.sign(
    {
      id: userId,
      email: localEmail,
      role: "mahasiswa",
      authProvider: "simat",
      simat: { nim: "abc" },
    },
    process.env.JWT_SECRET as string,
    { algorithm: "HS256", expiresIn: "5m" }
  );

  const res = await me(malformed);
  assert.equal(res.status, 401);
  assert.match(String(res.body.message), /tidak valid/i);
});

test("token sesi lama tanpa authProvider tetap diperlakukan lokal", async () => {
  const [rows] = await pool.query("SELECT id FROM users WHERE email = ?", [
    localEmail,
  ]);
  const userId = Number((rows as { id: number }[])[0]?.id);

  const legacy = jwt.sign(
    { id: userId, email: localEmail, role: "mahasiswa" },
    process.env.JWT_SECRET as string,
    { algorithm: "HS256", expiresIn: "5m" }
  );

  const res = await me(legacy);
  assert.equal(res.status, 200);
  assert.equal(res.body.user.authProvider, "local");
  assert.equal(res.body.user.simatVerified, false);
  assert.equal(res.body.user.nim, localNim);
});
