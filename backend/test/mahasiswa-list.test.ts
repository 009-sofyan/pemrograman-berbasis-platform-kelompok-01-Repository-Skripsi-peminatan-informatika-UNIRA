import test, { after, before } from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import request from "supertest";
import bcrypt from "bcrypt";
import type express from "express";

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

interface InsertResult {
  insertId: number;
  affectedRows: number;
}

interface MahasiswaListRow {
  id: number;
  userId: number;
  nama: string;
  email: string;
  nim: string;
  programStudi: string;
  statusAkademik: string | null;
  peminatan: string | null;
  simatLinked: boolean;
  identitySource: "simat" | "local";
  localNama: string;
  localEmail: string;
  localNim: string;
  localProgramStudi: string;
  localAvatarUrl: string | null;
  avatarUrl: string | null;
  avatarSource: "local" | "simat" | null;
  simatPhotoUrl: string | null;
}

const PASSWORD = "LocalPass123!";

let app: express.Express;
let pool: {
  query: (sql: string, values?: unknown[]) => Promise<[unknown, unknown]>;
  end: () => Promise<void>;
};

const suffix = crypto.randomBytes(6).toString("hex");
const base = crypto.randomInt(100_000_000, 600_000_000);

const tendikEmail = `daftar-tendik-${suffix}@example.test`;
const linkedEmail = `daftar-tertaut-${suffix}@example.test`;
const simatEmail = `daftar-simat-${suffix}@example.test`;
const localEmail = `daftar-lokal-${suffix}@example.test`;
const pendingEmail = `daftar-menunggu-${suffix}@example.test`;
const pendingSimatEmail = `daftar-menunggu-simat-${suffix}@example.test`;
const otherProviderEmail = `daftar-provider-lain-${suffix}@example.test`;
const mismatchEmail = `daftar-tidak-cocok-${suffix}@example.test`;

const linkedLocalNim = String(base + 1);
const linkedSimatNim = String(base + 2);
const localNim = String(base + 3);
const pendingNim = String(base + 4);
const otherProviderNim = String(base + 5);
const pendingSimatId = String(base + 6);
const mismatchLocalNim = String(base + 7);
const mismatchLinkedSimatId = String(base + 8);
const mismatchOtherSimatId = String(base + 9);

const linkedLocalAvatar = `/uploads/avatars/tertaut-${suffix}.png`;
const localAvatar = `/uploads/avatars/lokal-${suffix}.png`;
const linkedSnapshotThumbnail = `/foto/mahasiswa-${suffix}.jpg`;

const allEmails = [
  tendikEmail,
  linkedEmail,
  localEmail,
  pendingEmail,
  otherProviderEmail,
  mismatchEmail,
];
const allNims = [
  linkedLocalNim,
  linkedSimatNim,
  localNim,
  pendingNim,
  otherProviderNim,
  pendingSimatId,
  mismatchLocalNim,
  mismatchLinkedSimatId,
  mismatchOtherSimatId,
];

let tendikToken = "";
let linkedUserId = 0;
let localUserId = 0;
let pendingUserId = 0;
let otherProviderUserId = 0;
let mismatchUserId = 0;
let linkedMahasiswaId = 0;
let localMahasiswaId = 0;
let pendingMahasiswaId = 0;
let otherProviderMahasiswaId = 0;
let mismatchMahasiswaId = 0;

async function createMahasiswa(params: {
  nama: string;
  email: string;
  nim: string;
  peminatan: string | null;
  programStudi?: string;
  avatarUrl?: string | null;
}): Promise<number> {
  const passwordHash = await bcrypt.hash(PASSWORD, 4);
  const [inserted] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status, avatar_url) VALUES (?, ?, ?, 'mahasiswa', 'ACTIVE', ?)",
    [params.nama, params.email, passwordHash, params.avatarUrl ?? null]
  )) as [InsertResult, unknown];

  await pool.query(
    "INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan) VALUES (?, ?, ?, ?)",
    [
      inserted.insertId,
      params.nim,
      params.programStudi ?? "Informatika",
      params.peminatan,
    ]
  );

  return inserted.insertId;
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

before(async () => {
  app = (await import("../src/app.js")).default;
  const dbModule = await import("../src/db/index.js");
  pool = dbModule.pool as unknown as typeof pool;

  const tendikHash = await bcrypt.hash(PASSWORD, 4);
  const [tendikInserted] = (await pool.query(
    "INSERT INTO users (nama, email, password, role, status) VALUES (?, ?, ?, 'tendik', 'ACTIVE')",
    ["Tendik Daftar", tendikEmail, tendikHash]
  )) as [InsertResult, unknown];

  linkedUserId = await createMahasiswa({
    nama: "Mahasiswa Tertaut SIMAT",
    email: linkedEmail,
    nim: linkedLocalNim,
    peminatan: "Business Intelligence",
    programStudi: "Teknik Informatika",
    avatarUrl: linkedLocalAvatar,
  });
  localUserId = await createMahasiswa({
    nama: "Mahasiswa Akun Lokal",
    email: localEmail,
    nim: localNim,
    peminatan: null,
    avatarUrl: localAvatar,
  });
  pendingUserId = await createMahasiswa({
    nama: "Mahasiswa Menunggu Tautan",
    email: pendingEmail,
    nim: pendingNim,
    peminatan: "Smart Agriculture",
  });
  otherProviderUserId = await createMahasiswa({
    nama: "Mahasiswa Provider Lain",
    email: otherProviderEmail,
    nim: otherProviderNim,
    peminatan: null,
  });
  mismatchUserId = await createMahasiswa({
    nama: "Mahasiswa Snapshot Tidak Cocok",
    email: mismatchEmail,
    nim: mismatchLocalNim,
    peminatan: null,
  });

  linkedMahasiswaId = await findMahasiswaIdByUserId(linkedUserId);
  localMahasiswaId = await findMahasiswaIdByUserId(localUserId);
  pendingMahasiswaId = await findMahasiswaIdByUserId(pendingUserId);
  otherProviderMahasiswaId = await findMahasiswaIdByUserId(
    otherProviderUserId
  );
  mismatchMahasiswaId = await findMahasiswaIdByUserId(mismatchUserId);

  // Satu-satunya sumber status: baris user_auth_providers untuk provider simat.
  await pool.query(
    `INSERT INTO user_auth_providers
       (user_id, provider, provider_user_id, verified_by)
     VALUES (?, 'simat', ?, ?), (?, 'simat', ?, ?)`,
    [
      linkedUserId,
      linkedSimatNim,
      tendikInserted.insertId,
      mismatchUserId,
      mismatchLinkedSimatId,
      tendikInserted.insertId,
    ]
  );

  // Snapshot APPROVED yang cocok dengan tautan akun menjadi identitas tampilan.
  await pool.query(
    `INSERT INTO simat_link_requests
       (provider, provider_user_id, simat_nama, simat_email,
        simat_program_studi, simat_status_akademik, simat_thumbnail,
        target_user_id, is_new_account, status)
     VALUES ('simat', ?, 'Nama SIMAT Terverifikasi', ?,
             'Informatika', 'aktif', ?, ?, 0, 'APPROVED')`,
    [
      linkedSimatNim,
      simatEmail,
      linkedSnapshotThumbnail,
      linkedUserId,
    ]
  );

  // Permintaan yang masih menunggu belum dianggap tertaut.
  await pool.query(
    `INSERT INTO simat_link_requests
       (provider, provider_user_id, simat_nama, simat_email,
        simat_program_studi, simat_status_akademik, target_user_id,
        is_new_account, status)
     VALUES ('simat', ?, 'Nama SIMAT Menunggu', ?,
             'Informatika', 'aktif', ?, 0, 'PENDING')`,
    [pendingSimatId, pendingSimatEmail, pendingUserId]
  );

  // Snapshot APPROVED dengan subject berbeda tidak boleh dipakai akun ini.
  await pool.query(
    `INSERT INTO simat_link_requests
       (provider, provider_user_id, simat_nama, simat_email,
        simat_program_studi, simat_status_akademik, target_user_id,
        is_new_account, status)
     VALUES ('simat', ?, 'Nama SIMAT Salah', ?,
             'Informatika', 'aktif', ?, 0, 'APPROVED')`,
    [
      mismatchOtherSimatId,
      `salah-${suffix}@example.test`,
      mismatchUserId,
    ]
  );

  // Provider selain simat tidak boleh dihitung sebagai tautan SIMAT.
  await pool.query(
    `INSERT INTO user_auth_providers
       (user_id, provider, provider_user_id)
     VALUES (?, 'google', ?)`,
    [otherProviderUserId, `google-${suffix}`]
  );

  const login = await request(app)
    .post("/api/auth/login")
    .send({ email: tendikEmail, password: PASSWORD, role: "tendik" });
  assert.equal(login.status, 200);
  tendikToken = String(login.body.token);
});

after(async () => {
  try {
    if (pool) {
      const emailPlaceholders = allEmails.map(() => "?").join(",");
      const nimPlaceholders = allNims.map(() => "?").join(",");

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
        [...allNims, `google-${suffix}`, ...allEmails]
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
    if (pool) await pool.end();
  }
});

test("GET /api/mahasiswa menampilkan identitas snapshot SIMAT APPROVED dan memisahkan data lokal", async () => {
  const res = await request(app)
    .get("/api/mahasiswa")
    .set("Authorization", `Bearer ${tendikToken}`);

  assert.equal(res.status, 200);
  assert.ok(Array.isArray(res.body.data));

  const rows = res.body.data as MahasiswaListRow[];
  const byUserId = new Map(rows.map((row) => [row.userId, row]));

  const linked = byUserId.get(linkedUserId);
  const local = byUserId.get(localUserId);
  const pending = byUserId.get(pendingUserId);
  const otherProvider = byUserId.get(otherProviderUserId);
  const mismatch = byUserId.get(mismatchUserId);

  assert.ok(linked);
  assert.ok(local);
  assert.ok(pending);
  assert.ok(otherProvider);
  assert.ok(mismatch);

  assert.equal(linked.simatLinked, true);
  assert.equal(local.simatLinked, false);
  assert.equal(pending.simatLinked, false);
  assert.equal(otherProvider.simatLinked, false);
  assert.equal(mismatch.simatLinked, true);

  // Identitas tampilan akun tertaut berasal dari snapshot SIMAT APPROVED.
  assert.equal(linked.identitySource, "simat");
  assert.equal(linked.nama, "Nama SIMAT Terverifikasi");
  assert.equal(linked.email, simatEmail);
  assert.equal(linked.nim, linkedSimatNim);
  assert.equal(linked.programStudi, "Informatika");
  assert.equal(linked.statusAkademik, "aktif");

  // Data lokal tetap utuh dan terpisah untuk autentikasi/edit.
  assert.equal(linked.localNama, "Mahasiswa Tertaut SIMAT");
  assert.equal(linked.localEmail, linkedEmail);
  assert.equal(linked.localNim, linkedLocalNim);
  assert.equal(linked.localProgramStudi, "Teknik Informatika");
  assert.equal(linked.peminatan, "Business Intelligence");
  assert.equal(linked.localAvatarUrl, linkedLocalAvatar);
  assert.equal(linked.simatPhotoUrl, null);
  assert.equal(linked.avatarUrl, linkedLocalAvatar);
  assert.equal(linked.avatarSource, "local");

  // Akun lokal, menunggu, dan provider lain memakai identitas lokal.
  assert.equal(local.identitySource, "local");
  assert.equal(local.nama, "Mahasiswa Akun Lokal");
  assert.equal(local.email, localEmail);
  assert.equal(local.nim, localNim);
  assert.equal(local.programStudi, "Informatika");
  assert.equal(local.avatarUrl, localAvatar);
  assert.equal(local.avatarSource, "local");
  assert.equal(local.peminatan, null);

  assert.equal(pending.identitySource, "local");
  assert.equal(pending.nama, "Mahasiswa Menunggu Tautan");
  assert.equal(pending.email, pendingEmail);
  assert.equal(pending.nim, pendingNim);
  assert.equal(pending.peminatan, "Smart Agriculture");

  assert.equal(otherProvider.identitySource, "local");
  assert.equal(otherProvider.nama, "Mahasiswa Provider Lain");
  assert.equal(otherProvider.email, otherProviderEmail);
  assert.equal(otherProvider.nim, otherProviderNim);

  // Snapshot yang tidak cocok dengan subject tautan tidak dipakai.
  assert.equal(mismatch.identitySource, "local");
  assert.equal(mismatch.nama, "Mahasiswa Snapshot Tidak Cocok");
  assert.equal(mismatch.email, mismatchEmail);
  assert.equal(mismatch.nim, mismatchLocalNim);

  for (const row of [linked, local, pending, otherProvider, mismatch]) {
    assert.equal(typeof row.simatLinked, "boolean");
    assert.equal(typeof row.localNama, "string");
    assert.equal(typeof row.localEmail, "string");
    assert.equal(typeof row.localNim, "string");
    assert.equal(typeof row.localProgramStudi, "string");
  }
});

test("GET /api/mahasiswa/:id konsisten mengembalikan identitas tampilan dan data lokal", async () => {
  const cases = [
    [linkedMahasiswaId, linkedUserId, true, "simat"],
    [localMahasiswaId, localUserId, false, "local"],
    [pendingMahasiswaId, pendingUserId, false, "local"],
    [otherProviderMahasiswaId, otherProviderUserId, false, "local"],
    [mismatchMahasiswaId, mismatchUserId, true, "local"],
  ] as const;

  for (const [id, userId, linked, source] of cases) {
    const res = await request(app)
      .get(`/api/mahasiswa/${id}`)
      .set("Authorization", `Bearer ${tendikToken}`);

    assert.equal(res.status, 200);
    assert.equal(res.body.data.userId, userId);
    assert.equal(res.body.data.simatLinked, linked);
    assert.equal(res.body.data.identitySource, source);
  }

  const detail = await request(app)
    .get(`/api/mahasiswa/${linkedMahasiswaId}`)
    .set("Authorization", `Bearer ${tendikToken}`);

  assert.equal(detail.status, 200);
  assert.equal(detail.body.data.nama, "Nama SIMAT Terverifikasi");
  assert.equal(detail.body.data.email, simatEmail);
  assert.equal(detail.body.data.nim, linkedSimatNim);
  assert.equal(detail.body.data.localNama, "Mahasiswa Tertaut SIMAT");
  assert.equal(detail.body.data.localEmail, linkedEmail);
  assert.equal(detail.body.data.localNim, linkedLocalNim);
  assert.equal(detail.body.data.localProgramStudi, "Teknik Informatika");
});

test("foto SIMAT memakai proxy bertiket saat diizinkan tanpa membocorkan host", async () => {
  const previousEnabled = process.env.SIMAT_PHOTO_ENABLED;
  const previousBase = process.env.SIMAT_PHOTO_BASE_URL;

  process.env.SIMAT_PHOTO_ENABLED = "true";
  process.env.SIMAT_PHOTO_BASE_URL = "https://photos.example.test";

  try {
    const res = await request(app)
      .get("/api/mahasiswa")
      .set("Authorization", `Bearer ${tendikToken}`);

    assert.equal(res.status, 200);
    const rows = res.body.data as MahasiswaListRow[];
    const linked = rows.find((row) => row.userId === linkedUserId);
    const local = rows.find((row) => row.userId === localUserId);

    assert.ok(linked);
    assert.ok(local);
    assert.match(
      String(linked.simatPhotoUrl),
      /^\/api\/auth\/simat\/photo\?t=/
    );
    assert.equal(linked.avatarUrl, linked.simatPhotoUrl);
    assert.equal(linked.avatarSource, "simat");
    assert.equal(
      String(linked.simatPhotoUrl).includes("photos.example.test"),
      false
    );
    assert.equal(linked.localAvatarUrl, linkedLocalAvatar);

    // Akun lokal tetap memakai avatar lokal.
    assert.equal(local.simatPhotoUrl, null);
    assert.equal(local.avatarUrl, localAvatar);
    assert.equal(local.avatarSource, "local");
  } finally {
    if (previousEnabled === undefined) {
      delete process.env.SIMAT_PHOTO_ENABLED;
    } else {
      process.env.SIMAT_PHOTO_ENABLED = previousEnabled;
    }
    if (previousBase === undefined) {
      delete process.env.SIMAT_PHOTO_BASE_URL;
    } else {
      process.env.SIMAT_PHOTO_BASE_URL = previousBase;
    }
  }
});

test("GET /api/mahasiswa tidak menimpa data akun lokal di database", async () => {
  const res = await request(app)
    .get("/api/mahasiswa")
    .set("Authorization", `Bearer ${tendikToken}`);
  assert.equal(res.status, 200);

  const [userRows] = await pool.query(
    "SELECT nama, email, avatar_url FROM users WHERE id = ? LIMIT 1",
    [linkedUserId]
  );
  const user = (
    userRows as { nama: string; email: string; avatar_url: string | null }[]
  )[0];
  assert.ok(user);
  assert.equal(user.nama, "Mahasiswa Tertaut SIMAT");
  assert.equal(user.email, linkedEmail);
  assert.equal(user.avatar_url, linkedLocalAvatar);

  const [mhsRows] = await pool.query(
    "SELECT nim, program_studi FROM mahasiswa WHERE user_id = ? LIMIT 1",
    [linkedUserId]
  );
  const mhs = (
    mhsRows as { nim: string; program_studi: string }[]
  )[0];
  assert.ok(mhs);
  assert.equal(mhs.nim, linkedLocalNim);
  assert.equal(mhs.program_studi, "Teknik Informatika");
});
