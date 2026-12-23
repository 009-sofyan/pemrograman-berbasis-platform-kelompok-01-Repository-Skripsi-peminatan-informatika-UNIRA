import 'dotenv/config';
import mysql from 'mysql2/promise';
import { drizzle } from 'drizzle-orm/mysql2';
import * as schema from './schema.js';

const DEFAULT_DB_NAME = 'repository_skripsi_ftUnira';
const TEST_DB_NAME = 'repository_skripsi_ftunira_test';

const dbName = process.env.DB_NAME || DEFAULT_DB_NAME;

// Pengaman keras: pengujian tidak boleh pernah menyentuh database utama.
// Jalankan test dengan DB_NAME=repository_skripsi_ftunira_test secara
// eksplisit (misalnya melalui override environment proses).
if (process.env.NODE_ENV === 'test' && dbName !== TEST_DB_NAME) {
  throw new Error(
    `Penolakan koneksi database: NODE_ENV=test wajib memakai DB_NAME=${TEST_DB_NAME}, ` +
      `bukan "${dbName}". Setel DB_NAME secara eksplisit sebelum menjalankan test.`
  );
}

export const pool = mysql.createPool({
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT) || 3306,
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: dbName,
  connectionLimit: 10,
});

export const db = drizzle(pool, {
  schema,
  mode: 'default',
});
