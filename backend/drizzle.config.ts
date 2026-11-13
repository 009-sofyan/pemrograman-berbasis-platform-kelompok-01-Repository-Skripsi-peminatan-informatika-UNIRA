import 'dotenv/config';
import { defineConfig } from 'drizzle-kit';

const host = process.env.DB_HOST || 'localhost';
const port = process.env.DB_PORT || '3306';
const user = encodeURIComponent(process.env.DB_USER || 'root');
const password = encodeURIComponent(process.env.DB_PASSWORD || '');
const database = process.env.DB_NAME || 'repository_skripsi_ftUnira';

// "root" tanpa password -> mysql://root@host, dengan password -> mysql://root:pw@host
const auth = password ? `${user}:${password}` : user;

export default defineConfig({
  schema: './src/db/schema.ts',
  out: './drizzle',
  dialect: 'mysql',
  dbCredentials: {
    url: `mysql://${auth}@${host}:${port}/${database}`,
  },
});