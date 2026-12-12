import bcrypt from "bcrypt";
import { eq } from "drizzle-orm";

import { db, pool } from "../index.js";
import { users } from "../users.js";

/**
 * Akun lokal khusus pengujian untuk role Tendik dan Kaprodi.
 *
 * Hanya boleh dijalankan pada database pengujian `repository_skripsi_ftunira_test`
 * dan selalu ditolak saat `NODE_ENV=production`.
 * Akun mahasiswa yang sudah ada — termasuk pendaftar SIMAT yang masih
 * menunggu verifikasi — tidak pernah diubah atau dihapus oleh seed ini.
 */
const TEST_ROLE_ACCOUNTS = [
  {
    nama: "Admin Tendik (Uji)",
    email: "tendik@unira.com",
    password: "tendik123",
    role: "tendik" as const,
  },
  {
    nama: "Ketua Program Studi (Uji)",
    email: "kaprodi@unira.com",
    password: "kaprodi123",
    role: "kaprodi" as const,
  },
] as const;

const TEST_DATABASE_NAME = "repository_skripsi_ftunira_test";

function ensureTestDatabase(): void {
  const nodeEnv = (process.env.NODE_ENV ?? "").trim().toLowerCase();

  if (nodeEnv === "production") {
    throw new Error(
      "Seed akun role dibatalkan: seed tidak boleh dijalankan saat NODE_ENV=production."
    );
  }

  const database = (process.env.DB_NAME ?? "").trim().toLowerCase();

  if (database !== TEST_DATABASE_NAME) {
    throw new Error(
      `Seed akun role dibatalkan: DB_NAME harus persis "${TEST_DATABASE_NAME}". ` +
        "Database utama atau database lain tidak boleh dipakai."
    );
  }
}

async function seedRoleUsers(): Promise<void> {
  ensureTestDatabase();

  for (const akun of TEST_ROLE_ACCOUNTS) {
    const passwordHash = await bcrypt.hash(akun.password, 10);
    const [existing] = await db
      .select({ id: users.id })
      .from(users)
      .where(eq(users.email, akun.email))
      .limit(1);

    if (existing) {
      await db
        .update(users)
        .set({
          nama: akun.nama,
          password: passwordHash,
          role: akun.role,
          status: "ACTIVE",
          rejectReason: null,
        })
        .where(eq(users.id, existing.id));

      console.log(`Diperbarui: ${akun.email} (${akun.role})`);
      continue;
    }

    await db.insert(users).values({
      nama: akun.nama,
      email: akun.email,
      password: passwordHash,
      role: akun.role,
      status: "ACTIVE",
    });

    console.log(`Dibuat    : ${akun.email} (${akun.role})`);
  }

  console.log("");
  console.log("Akun lokal pengujian siap dipakai:");
  for (const akun of TEST_ROLE_ACCOUNTS) {
    console.log(`  ${akun.role.padEnd(8)} | ${akun.email} | ${akun.password}`);
  }
}

seedRoleUsers()
  .catch((error) => {
    console.error("Seed akun role pengujian gagal:", error);
    process.exitCode = 1;
  })
  .finally(async () => {
    await pool.end();
  });
