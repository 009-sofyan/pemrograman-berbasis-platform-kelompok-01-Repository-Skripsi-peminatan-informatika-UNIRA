import test, { after, before } from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import request from "supertest";
import jwt from "jsonwebtoken";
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

interface InsertResult {
  insertId: number;
  affectedRows: number;
}

interface UserDbRow {
  id: number;
  email: string;
  role: "mahasiswa" | "kaprodi" | "tendik";
  status: "ACTIVE" | "PENDING_VERIFICATION" | "REJECTED";
  claim_nim: string | null;
  verified_by: number | null;
  verified_at: Date | null;
  reject_reason: string | null;
}

interface QueueLocalItem {
  uid: string;
  kategori: "LOKAL";
  status: string;
  registration: {
    id: number;
    nama: string;
    email: string;
    nimClaim: string | null;
    programStudiClaim: string | null;
    status: string;
  };
}

interface QueueSimatItem {
  uid: string;
  kategori: "SIMAT";
  status: string;
  link: {
    id: number;
    providerUserId: string;
    simatNama: string;
    targetUserId: number | null;
    isNewAccount: boolean;
    status: "PENDING" | "APPROVED" | "REJECTED";
    target: { id: number; nama: string; email: string } | null;
  };
}

type QueueItem = QueueLocalItem | QueueSimatItem;

interface QueueResponse {
  message: string;
  kategori: "SEMUA" | "LOKAL" | "SIMAT";
  data: QueueItem[];
  total: number;
  page: number;
  limit: number;
  counts: Record<string, number>;
  pendingByCategory: Record<"SEMUA" | "LOKAL" | "SIMAT", number>;
}

let app: express.Express;
let pool: {
  query: (
    sql: string,
    values?: unknown[]
  ) => Promise<[unknown, unknown]>;
  end: () => Promise<void>;
};

const suffix = crypto.randomBytes(6).toString("hex");
const password = "Verification123!";
const tag = `verif-${suffix}`;

const tendikEmail = `tendik-${suffix}@example.test`;
const mahasiswaEmail = `mahasiswa-${suffix}@example.test`;
const kaprodiEmail = `kaprodi-${suffix}@example.test`;
const localPendingEmail = `${tag}-lokal-baru@example.test`;
const localActiveEmail = `${tag}-lokal-aktif@example.test`;
const simatNewEmail = `${tag}-simat-baru@example.test`;
const oldAccountEmail = `${tag}-simat-lama@example.test`;
const rejectedEmail = `${tag}-ditolak@example.test`;

const nims = {
  localPending: `1${crypto.randomInt(100000000, 999999999)}`,
  simatNew: `2${crypto.randomInt(100000000, 999999999)}`,
  oldAccount: `3${crypto.randomInt(100000000, 999999999)}`,
  localActive: `4${crypto.randomInt(100000000, 999999999)}`,
  approvedLocal: `5${crypto.randomInt(100000000, 999999999)}`,
};

let tendikId = 0;
let mahasiswaId = 0;
let kaprodiId = 0;
let localPendingId = 0;
let localActiveId = 0;
let simatNewUserId = 0;
let oldAccountId = 0;

const fixtureEmails = [
  tendikEmail,
  mahasiswaEmail,
  kaprodiEmail,
  localPendingEmail,
  localActiveEmail,
  simatNewEmail,
  oldAccountEmail,
  rejectedEmail,
];
const fixtureNims = Object.values(nims);

function authHeader(user: {
  id: number;
  email: string;
  role: "mahasiswa" | "kaprodi" | "tendik";
}): string {
  const token = jwt.sign(
    {
      id: user.id,
      email: user.email,
      role: user.role,
    },
    process.env.JWT_SECRET as string,
    { algorithm: "HS256", expiresIn: "10m" }
  );
  return `Bearer ${token}`;
}

async function insertUser(input: {
  nama: string;
  email: string;
  role: "mahasiswa" | "kaprodi" | "tendik";
  status: "ACTIVE" | "PENDING_VERIFICATION" | "REJECTED";
  passwordHash: string;
  claimNim?: string;
  claimProgramStudi?: string;
}): Promise<number> {
  const [result] = (await pool.query(
    `INSERT INTO users
      (nama, email, password, role, status, claim_nim, claim_program_studi)
     VALUES (?, ?, ?, ?, ?, ?, ?)`,
    [
      input.nama,
      input.email,
      input.passwordHash,
      input.role,
      input.status,
      input.claimNim ?? null,
      input.claimProgramStudi ?? null,
    ]
  )) as [InsertResult, unknown];
  return result.insertId;
}

async function insertLinkRequest(input: {
  providerUserId: string;
  simatNama: string;
  simatEmail: string;
  targetUserId: number;
  isNewAccount: boolean;
  status?: "PENDING" | "APPROVED" | "REJECTED";
}): Promise<number> {
  const [result] = (await pool.query(
    `INSERT INTO simat_link_requests
      (provider, provider_user_id, simat_nama, simat_email,
       simat_program_studi, simat_status_akademik, target_user_id,
       is_new_account, status, requested_at)
     VALUES ('simat', ?, ?, ?, 'Informatika', 'aktif', ?, ?, ?, NOW())`,
    [
      input.providerUserId,
      input.simatNama,
      input.simatEmail,
      input.targetUserId,
      input.isNewAccount ? 1 : 0,
      input.status ?? "PENDING",
    ]
  )) as [InsertResult, unknown];
  return result.insertId;
}

async function findUser(email: string): Promise<UserDbRow | null> {
  const [rows] = await pool.query(
    `SELECT id, email, role, status, claim_nim, verified_by, verified_at,
            reject_reason
     FROM users
     WHERE email = ?
     LIMIT 1`,
    [email]
  );
  return (rows as UserDbRow[])[0] ?? null;
}

async function getQueue(
  token: string,
  query: Record<string, string | number>
): Promise<QueueResponse> {
  const res = await request(app)
    .get("/api/tendik/antrean-verifikasi")
    .query(query)
    .set("Authorization", token);
  assert.equal(res.status, 200, JSON.stringify(res.body));
  return res.body as QueueResponse;
}

function findLocal(
  response: QueueResponse,
  email: string
): QueueLocalItem | undefined {
  return response.data.find(
    (item): item is QueueLocalItem =>
      item.kategori === "LOKAL" && item.registration.email === email
  );
}

function findSimat(
  response: QueueResponse,
  providerUserId: string
): QueueSimatItem | undefined {
  return response.data.find(
    (item): item is QueueSimatItem =>
      item.kategori === "SIMAT" &&
      item.link.providerUserId === providerUserId
  );
}

before(async () => {
  app = (await import("../src/app.js")).default;
  const dbModule = await import("../src/db/index.js");
  pool = dbModule.pool as unknown as typeof pool;

  const passwordHash = await bcrypt.hash(password, 4);

  tendikId = await insertUser({
    nama: `Tendik ${suffix}`,
    email: tendikEmail,
    role: "tendik",
    status: "ACTIVE",
    passwordHash,
  });
  mahasiswaId = await insertUser({
    nama: `Mahasiswa ${suffix}`,
    email: mahasiswaEmail,
    role: "mahasiswa",
    status: "ACTIVE",
    passwordHash,
  });
  kaprodiId = await insertUser({
    nama: `Kaprodi ${suffix}`,
    email: kaprodiEmail,
    role: "kaprodi",
    status: "ACTIVE",
    passwordHash,
  });

  localPendingId = await insertUser({
    nama: `Lokal Baru ${suffix}`,
    email: localPendingEmail,
    role: "mahasiswa",
    status: "PENDING_VERIFICATION",
    passwordHash,
    claimNim: nims.localPending,
    claimProgramStudi: "Informatika",
  });

  localActiveId = await insertUser({
    nama: `Lokal Aktif ${suffix}`,
    email: localActiveEmail,
    role: "mahasiswa",
    status: "ACTIVE",
    passwordHash,
    claimNim: nims.localActive,
    claimProgramStudi: "Informatika",
  });
  await pool.query(
    `INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan)
     VALUES (?, ?, 'Informatika', 'Business Intelligence')`,
    [localActiveId, nims.localActive]
  );

  // Akun lama dengan NIM sama yang mengajukan penautan SIMAT. Ia tetap
  // merupakan registrasi lokal, tetapi di tab Semua hanya tampil sekali.
  oldAccountId = await insertUser({
    nama: `Akun Lama ${suffix}`,
    email: oldAccountEmail,
    role: "mahasiswa",
    status: "ACTIVE",
    passwordHash,
    claimNim: nims.oldAccount,
    claimProgramStudi: "Informatika",
  });
  await pool.query(
    `INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan)
     VALUES (?, ?, 'Informatika', NULL)`,
    [oldAccountId, nims.oldAccount]
  );
  await insertLinkRequest({
    providerUserId: nims.oldAccount,
    simatNama: `Akun Lama ${suffix}`,
    simatEmail: oldAccountEmail,
    targetUserId: oldAccountId,
    isNewAccount: false,
  });

  // Akun baru hasil login SIMAT: memiliki baris users PENDING sekaligus
  // permintaan penautan baru. Tidak boleh tampil sebagai registrasi lokal.
  simatNewUserId = await insertUser({
    nama: `Baru SIMAT ${suffix}`,
    email: simatNewEmail,
    role: "mahasiswa",
    status: "PENDING_VERIFICATION",
    passwordHash,
    claimNim: nims.simatNew,
    claimProgramStudi: "Informatika",
  });
  await insertLinkRequest({
    providerUserId: nims.simatNew,
    simatNama: `Baru SIMAT ${suffix}`,
    simatEmail: simatNewEmail,
    targetUserId: simatNewUserId,
    isNewAccount: true,
  });
});

after(async () => {
  try {
    if (!pool) return;

    await pool.query(
      `DELETE FROM simat_link_requests
       WHERE provider = 'simat'
         AND provider_user_id IN (?, ?, ?)`,
      [nims.oldAccount, nims.simatNew, nims.approvedLocal]
    );
    const [rows] = await pool.query(
      `SELECT id FROM users WHERE email IN (?, ?, ?, ?, ?, ?, ?, ?)`,
      fixtureEmails
    );
    const ids = (rows as Array<{ id: number }>).map((row) => row.id);
    if (ids.length > 0) {
      const marks = ids.map(() => "?").join(", ");
      await pool.query(`DELETE FROM mahasiswa WHERE user_id IN (${marks})`, ids);
      await pool.query(
        `DELETE FROM user_auth_providers WHERE user_id IN (${marks})`,
        ids
      );
      await pool.query(
        `DELETE FROM simat_link_requests WHERE target_user_id IN (${marks})`,
        ids
      );
      await pool.query(`DELETE FROM users WHERE id IN (${marks})`, ids);
    }
  } finally {
    if (pool) await pool.end();
  }
});

test("antrean verifikasi memvalidasi akses Tendik dan query", async () => {
  const anonymous = await request(app).get("/api/tendik/antrean-verifikasi");
  assert.equal(anonymous.status, 401);

  for (const actor of [
    { id: mahasiswaId, email: mahasiswaEmail, role: "mahasiswa" as const },
    { id: kaprodiId, email: kaprodiEmail, role: "kaprodi" as const },
  ]) {
    const res = await request(app)
      .get("/api/tendik/antrean-verifikasi")
      .set("Authorization", authHeader(actor));
    assert.equal(res.status, 403, `role ${actor.role} harus ditolak`);
  }

  const tendikToken = authHeader({
    id: tendikId,
    email: tendikEmail,
    role: "tendik",
  });

  const invalidKategori = await request(app)
    .get("/api/tendik/antrean-verifikasi")
    .query({ kategori: "LAINNYA" })
    .set("Authorization", tendikToken);
  assert.equal(invalidKategori.status, 400);

  const invalidStatus = await request(app)
    .get("/api/tendik/antrean-verifikasi")
    .query({ status: "DISABLED" })
    .set("Authorization", tendikToken);
  assert.equal(invalidStatus.status, 400);
});

test("tab Semua menggabungkan registrasi lokal dan SIMAT tanpa duplikasi", async () => {
  const tendikToken = authHeader({
    id: tendikId,
    email: tendikEmail,
    role: "tendik",
  });

  const semua = await getQueue(tendikToken, {
    kategori: "SEMUA",
    q: tag,
    page: 1,
    limit: 50,
  });

  assert.equal(semua.kategori, "SEMUA");
  assert.equal(semua.total, 4);
  assert.equal(semua.data.length, 4);
  assert.equal(new Set(semua.data.map((item) => item.uid)).size, 4);

  const local = findLocal(semua, localPendingEmail);
  assert.ok(local, "registrasi lokal baru harus tampil di tab Semua");
  assert.equal(local.status, "PENDING_VERIFICATION");
  assert.equal(local.registration.id, localPendingId);
  assert.ok(findLocal(semua, localActiveEmail));

  const simatBaru = findSimat(semua, nims.simatNew);
  assert.ok(simatBaru, "pengajuan SIMAT akun baru harus tampil");
  assert.equal(simatBaru.status, "PENDING_VERIFICATION");
  assert.equal(simatBaru.link.isNewAccount, true);
  assert.equal(simatBaru.link.target?.id, simatNewUserId);

  const simatLama = findSimat(semua, nims.oldAccount);
  assert.ok(simatLama, "pengajuan SIMAT akun lama harus tampil");
  assert.equal(simatLama.link.isNewAccount, false);
  assert.equal(simatLama.link.target?.id, oldAccountId);

  // Akun baru SIMAT tidak boleh muncul juga sebagai registrasi lokal.
  assert.equal(findLocal(semua, simatNewEmail), undefined);
  // Akun lama yang mengajukan penautan tidak boleh muncul dua kali.
  assert.equal(
    semua.data.filter(
      (item) =>
        (item.kategori === "LOKAL" &&
          item.registration.id === oldAccountId) ||
        (item.kategori === "SIMAT" &&
          item.link.targetUserId === oldAccountId)
    ).length,
    1
  );
});

test("filter kategori lokal dan SIMAT memisahkan data sesuai asalnya", async () => {
  const tendikToken = authHeader({
    id: tendikId,
    email: tendikEmail,
    role: "tendik",
  });

  const lokal = await getQueue(tendikToken, {
    kategori: "LOKAL",
    q: tag,
    page: 1,
    limit: 50,
  });
  assert.equal(lokal.kategori, "LOKAL");
  assert.ok(findLocal(lokal, localPendingEmail));
  assert.ok(findLocal(lokal, localActiveEmail));
  assert.ok(
    findLocal(lokal, oldAccountEmail),
    "registrasi manual lama tetap masuk Registrasi Lokal"
  );
  assert.equal(findLocal(lokal, simatNewEmail), undefined);
  assert.equal(
    lokal.data.some((item) => item.kategori === "SIMAT"),
    false
  );

  const simat = await getQueue(tendikToken, {
    kategori: "SIMAT",
    q: tag,
    page: 1,
    limit: 50,
  });
  assert.equal(simat.kategori, "SIMAT");
  assert.ok(findSimat(simat, nims.simatNew));
  assert.ok(findSimat(simat, nims.oldAccount));
  assert.equal(
    simat.data.some((item) => item.kategori === "LOKAL"),
    false
  );
  assert.equal(
    simat.data.some(
      (item) =>
        item.kategori === "SIMAT" &&
        item.link.providerUserId === nims.localPending
    ),
    false
  );
});

test("pencarian, filter status, dan pagination antrean gabungan konsisten", async () => {
  const tendikToken = authHeader({
    id: tendikId,
    email: tendikEmail,
    role: "tendik",
  });

  const cariEmail = await getQueue(tendikToken, {
    kategori: "SEMUA",
    q: localPendingEmail,
  });
  assert.equal(cariEmail.total, 1);
  assert.ok(findLocal(cariEmail, localPendingEmail));

  const cariNimSimat = await getQueue(tendikToken, {
    kategori: "SEMUA",
    q: nims.simatNew,
  });
  assert.equal(cariNimSimat.total, 1);
  assert.ok(findSimat(cariNimSimat, nims.simatNew));

  const pending = await getQueue(tendikToken, {
    kategori: "SEMUA",
    status: "PENDING_VERIFICATION",
    q: tag,
  });
  assert.equal(pending.total, 3);
  assert.ok(findLocal(pending, localPendingEmail));
  assert.equal(findLocal(pending, localPendingEmail)?.status, "PENDING_VERIFICATION");
  assert.ok(findSimat(pending, nims.simatNew));
  assert.ok(findSimat(pending, nims.oldAccount));
  assert.ok(pending.pendingByCategory.SEMUA >= 3);

  const active = await getQueue(tendikToken, {
    kategori: "SEMUA",
    status: "ACTIVE",
    q: tag,
  });
  assert.equal(active.total, 1);
  assert.ok(findLocal(active, localActiveEmail));
  // Akun lama yang sedang menunggu penautan hanya tampil sebagai item SIMAT
  // (berstatus menunggu) sehingga tidak terduplikasi sebagai lokal aktif.
  assert.equal(
    active.data.some(
      (item) =>
        item.kategori === "LOKAL" &&
        item.registration.id === oldAccountId
    ),
    false
  );

  const page1 = await getQueue(tendikToken, {
    kategori: "SEMUA",
    q: tag,
    page: 1,
    limit: 2,
  });
  assert.equal(page1.total, 4);
  assert.equal(page1.data.length, 2);
  const page2 = await getQueue(tendikToken, {
    kategori: "SEMUA",
    q: tag,
    page: 2,
    limit: 2,
  });
  assert.equal(page2.data.length, 2);
  const allUids = new Set([
    ...page1.data.map((item) => item.uid),
    ...page2.data.map((item) => item.uid),
  ]);
  assert.equal(allUids.size, 4);
});

test("persetujuan item SIMAT dari antrean mengaktifkan akun baru dan menghapusnya dari antrean", async () => {
  const tendikToken = authHeader({
    id: tendikId,
    email: tendikEmail,
    role: "tendik",
  });

  const queue = await getQueue(tendikToken, {
    kategori: "SIMAT",
    status: "PENDING_VERIFICATION",
    q: nims.simatNew,
  });
  const item = findSimat(queue, nims.simatNew);
  assert.ok(item);

  const approved = await request(app)
    .post(`/api/tendik/tautan-simat/${item.link.id}/setujui`)
    .set("Authorization", tendikToken)
    .send({});
  assert.equal(approved.status, 200, JSON.stringify(approved.body));

  const user = await findUser(simatNewEmail);
  assert.ok(user);
  assert.equal(user.status, "ACTIVE");
  assert.equal(user.claim_nim, nims.simatNew);
  assert.equal(user.verified_by, tendikId);
  assert.ok(user.verified_at);

  const [mahasiswaRows] = await pool.query(
    "SELECT nim, program_studi FROM mahasiswa WHERE user_id = ?",
    [simatNewUserId]
  );
  const mahasiswaRow = (
    mahasiswaRows as Array<{ nim: string; program_studi: string }>
  )[0];
  assert.ok(mahasiswaRow);
  assert.equal(mahasiswaRow.nim, nims.simatNew);
  assert.equal(mahasiswaRow.program_studi, "Informatika");

  const [providerRows] = await pool.query(
    `SELECT provider, provider_user_id FROM user_auth_providers
     WHERE user_id = ?`,
    [simatNewUserId]
  );
  const providerRow = (
    providerRows as Array<{ provider: string; provider_user_id: string }>
  )[0];
  assert.ok(providerRow);
  assert.equal(providerRow.provider, "simat");
  assert.equal(providerRow.provider_user_id, nims.simatNew);

  const afterApprove = await getQueue(tendikToken, {
    kategori: "SEMUA",
    status: "PENDING_VERIFICATION",
    q: nims.simatNew,
  });
  assert.equal(afterApprove.total, 0);

  const repeated = await request(app)
    .post(`/api/tendik/tautan-simat/${item.link.id}/setujui`)
    .set("Authorization", tendikToken)
    .send({});
  assert.equal(repeated.status, 409);
});

test("penolakan item SIMAT menyimpan alasan dan menolak akun baru terkait", async () => {
  const tendikToken = authHeader({
    id: tendikId,
    email: tendikEmail,
    role: "tendik",
  });

  const reason = "Data identitas SIMAT belum sesuai arsip akademik";

  const pendingId = await insertUser({
    nama: `Akan Ditolak ${suffix}`,
    email: rejectedEmail,
    role: "mahasiswa",
    status: "PENDING_VERIFICATION",
    passwordHash: await bcrypt.hash(password, 4),
    claimNim: nims.approvedLocal,
    claimProgramStudi: "Informatika",
  });
  const requestId = await insertLinkRequest({
    providerUserId: nims.approvedLocal,
    simatNama: `Akan Ditolak ${suffix}`,
    simatEmail: rejectedEmail,
    targetUserId: pendingId,
    isNewAccount: true,
  });

  const queue = await getQueue(tendikToken, {
    kategori: "SIMAT",
    q: nims.approvedLocal,
  });
  const item = findSimat(queue, nims.approvedLocal);
  assert.ok(item);
  assert.equal(item.link.id, requestId);

  const res = await request(app)
    .post(`/api/tendik/tautan-simat/${requestId}/tolak`)
    .set("Authorization", tendikToken)
    .send({ alasan: reason });
  assert.equal(res.status, 200, JSON.stringify(res.body));

  const user = await findUser(rejectedEmail);
  assert.ok(user);
  assert.equal(user.status, "REJECTED");
  assert.equal(user.reject_reason, reason);

  const afterReject = await getQueue(tendikToken, {
    kategori: "SIMAT",
    status: "REJECTED",
    q: nims.approvedLocal,
  });
  const rejectedItem = findSimat(afterReject, nims.approvedLocal);
  assert.ok(rejectedItem);
  assert.equal(rejectedItem.link.status, "REJECTED");
  assert.equal(afterReject.total, 1);
  void fixtureNims;
});
