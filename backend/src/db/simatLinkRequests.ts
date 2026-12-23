import {
  boolean,
  index,
  int,
  mysqlEnum,
  mysqlTable,
  timestamp,
  uniqueIndex,
  varchar,
} from "drizzle-orm/mysql-core";
import { users } from "./users.js";

export const SIMAT_LINK_REQUEST_STATUSES = [
  "PENDING",
  "APPROVED",
  "REJECTED",
] as const;

export type SimatLinkRequestStatus =
  (typeof SIMAT_LINK_REQUEST_STATUSES)[number];

/**
 * Permintaan penautan identitas SIMAT yang menunggu keputusan Tendik.
 *
 * Profil SIMAT yang tersimpan di sini sudah lolos validasi login (NIM, tipe
 * akun, program studi, status akademik) dan tidak memuat password/token.
 * Satu identitas SIMAT hanya memiliki satu baris permintaan; login berulang
 * memakai baris yang sama sehingga tidak membuat antrean duplikat.
 */
export const simatLinkRequests = mysqlTable(
  "simat_link_requests",
  {
    id: int("id").autoincrement().primaryKey(),
    provider: varchar("provider", { length: 32 }).notNull().default("simat"),
    providerUserId: varchar("provider_user_id", { length: 64 }).notNull(),
    simatNama: varchar("simat_nama", { length: 100 }).notNull(),
    simatEmail: varchar("simat_email", { length: 100 }).notNull(),
    simatProgramStudi: varchar("simat_program_studi", {
      length: 100,
    }).notNull(),
    simatStatusAkademik: varchar("simat_status_akademik", {
      length: 50,
    }).notNull(),
    /**
     * Path relatif foto profil SIMAT dari login yang sudah divalidasi. Hanya
     * diisi bila penggunaan foto SIMAT diizinkan oleh konfigurasi; nilainya
     * tidak pernah berupa URL absolut.
     */
    simatThumbnail: varchar("simat_thumbnail", { length: 500 }),
    // Kosong bila konflik identitas belum dapat dipetakan ke akun tertentu.
    targetUserId: int("target_user_id").references(() => users.id, {
      onDelete: "cascade",
    }),
    isNewAccount: boolean("is_new_account").notNull().default(false),
    status: mysqlEnum("status", SIMAT_LINK_REQUEST_STATUSES)
      .notNull()
      .default("PENDING"),
    requestedAt: timestamp("requested_at").notNull().defaultNow(),
    reviewedBy: int("reviewed_by").references(() => users.id, {
      onDelete: "set null",
    }),
    reviewedAt: timestamp("reviewed_at"),
    rejectReason: varchar("reject_reason", { length: 500 }),
  },
  (table) => [
    uniqueIndex("uq_simat_link_request_subject").on(
      table.provider,
      table.providerUserId
    ),
    index("idx_simat_link_request_status").on(table.status),
    index("idx_simat_link_request_target").on(table.targetUserId),
  ]
);
