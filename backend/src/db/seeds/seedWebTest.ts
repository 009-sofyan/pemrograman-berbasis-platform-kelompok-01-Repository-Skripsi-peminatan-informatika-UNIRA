import bcrypt from "bcrypt";
import { eq } from "drizzle-orm";

import { db, pool } from "../index.js";
import { mahasiswa } from "../mahasiswa.js";
import { users } from "../users.js";

/**
 * Akun mahasiswa fiktif khusus pengujian web lokal.
 *
 * Nilai akun sengaja dibuat sama dengan akun mock SIMAT di
 * `src/services/simat/mockClient.ts` (NIM 2024000001) agar:
 * 1. login lokal dan login SIMAT mode mock menunjuk ke akun Repository yang sama;
 * 2. nama, NIM, email, dan program studi konsisten di dashboard, navbar,
 *    sidebar, dan halaman profil;
 * 3. status akademik dapat diuji lewat SIMAT mode mock tanpa memanggil API asli.
 */
const TEST_ACCOUNT = {
  nama: "Raka Fiktif Pratama",
  email: "fiktif.informatika@example.test",
  password: "WebTest#2026",
  nim: "2024000001",
  programStudi: "Informatika",
  peminatan: "Business Intelligence",
} as const;

const TEST_DATABASE_NAME = "repository_skripsi_ftunira_test";

function ensureTestDatabase(): void {
  const nodeEnv = (process.env.NODE_ENV ?? "").trim().toLowerCase();

  if (nodeEnv === "production") {
    throw new Error(
      "Seed pengujian dibatalkan: seed tidak boleh dijalankan saat NODE_ENV=production."
    );
  }

  const database = (process.env.DB_NAME ?? "").trim().toLowerCase();

  if (database !== TEST_DATABASE_NAME) {
    throw new Error(
      `Seed pengujian dibatalkan: DB_NAME harus persis "${TEST_DATABASE_NAME}". ` +
        "Database utama atau database lain tidak boleh dipakai."
    );
  }
}

async function seedWebTest(): Promise<void> {
  ensureTestDatabase();

  const passwordHash = await bcrypt.hash(TEST_ACCOUNT.password, 10);

  await db
    .insert(users)
    .values({
      nama: TEST_ACCOUNT.nama,
      email: TEST_ACCOUNT.email,
      password: passwordHash,
      role: "mahasiswa",
      status: "ACTIVE",
      claimNim: TEST_ACCOUNT.nim,
      claimProgramStudi: TEST_ACCOUNT.programStudi,
      verifiedAt: new Date(),
    })
    .onDuplicateKeyUpdate({
      set: {
        nama: TEST_ACCOUNT.nama,
        password: passwordHash,
        role: "mahasiswa",
        status: "ACTIVE",
        claimNim: TEST_ACCOUNT.nim,
        claimProgramStudi: TEST_ACCOUNT.programStudi,
        verifiedAt: new Date(),
      },
    });

  const [user] = await db
    .select({ id: users.id })
    .from(users)
    .where(eq(users.email, TEST_ACCOUNT.email))
    .limit(1);

  if (!user) {
    throw new Error(`Akun uji ${TEST_ACCOUNT.email} gagal dibuat.`);
  }

  await db
    .insert(mahasiswa)
    .values({
      userId: user.id,
      nim: TEST_ACCOUNT.nim,
      programStudi: TEST_ACCOUNT.programStudi,
      peminatan: TEST_ACCOUNT.peminatan,
    })
    .onDuplicateKeyUpdate({
      set: {
        nim: TEST_ACCOUNT.nim,
        programStudi: TEST_ACCOUNT.programStudi,
        peminatan: TEST_ACCOUNT.peminatan,
      },
    });

  console.log("Akun uji web siap:");
  console.log(`  Nama        : ${TEST_ACCOUNT.nama}`);
  console.log(`  Email lokal : ${TEST_ACCOUNT.email}`);
  console.log(`  Password    : ${TEST_ACCOUNT.password}`);
  console.log(`  NIM         : ${TEST_ACCOUNT.nim}`);
  console.log(`  Prodi       : ${TEST_ACCOUNT.programStudi}`);
  console.log(`  Peminatan   : ${TEST_ACCOUNT.peminatan}`);
  console.log("  Login SIMAT : NIM di atas + password MockPass#2024 (mode mock)");
}

seedWebTest()
  .catch((error) => {
    console.error("Seed akun uji web gagal:", error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
