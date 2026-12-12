
import bcrypt from "bcrypt";
import { db, pool } from "../index.js";
import { users } from "../users.js";

const TEST_DATABASE_NAME = "repository_skripsi_ftunira_test";

/**
 * Akun demo hanya boleh dibuat pada database pengujian. Seed ini tidak boleh
 * dijalankan saat NODE_ENV=production maupun pada database utama.
 */
function ensureTestDatabase(): void {
  const nodeEnv = (process.env.NODE_ENV ?? "").trim().toLowerCase();

  if (nodeEnv === "production") {
    throw new Error(
      "Seed akun demo dibatalkan: tidak boleh dijalankan saat NODE_ENV=production."
    );
  }

  const database = (process.env.DB_NAME ?? "").trim().toLowerCase();

  if (database !== TEST_DATABASE_NAME) {
    throw new Error(
      `Seed akun demo dibatalkan: DB_NAME harus persis "${TEST_DATABASE_NAME}".`
    );
  }
}

async function seedUsers() {
  try {
    ensureTestDatabase();

    const akun = [
      {
        nama: "Admin Tendik",
        email: "tendik@unira.com",
        password: "tendik123",
        role: "tendik" as const,
      },
      {
        nama: "Ketua Program Studi",
        email: "kaprodi@unira.com",
        password: "kaprodi123",
        role: "kaprodi" as const,
      },
      {
        nama: "Mahasiswa UNIRA",
        email: "mahasiswa@unira.ac.id",
        password: "121212",
        role: "mahasiswa" as const,
      },
    ];

    for (const akunBaru of akun) {
      const passwordHash = await bcrypt.hash(
        akunBaru.password,
        10
      );

      await db
        .insert(users)
        .values({
          nama: akunBaru.nama,
          email: akunBaru.email,
          password: passwordHash,
          role: akunBaru.role,
        })
        .onDuplicateKeyUpdate({
          set: {
            nama: akunBaru.nama,
            password: passwordHash,
            role: akunBaru.role,
          },
        });

      console.log(`Akun ${akunBaru.role} berhasil disiapkan`);
    }

    console.log("Seed users berhasil dijalankan");
  } catch (error) {
    console.error("Seed users gagal:", error);
    process.exitCode = 1;
  } finally {
    await pool.end();
  }
}

seedUsers();
