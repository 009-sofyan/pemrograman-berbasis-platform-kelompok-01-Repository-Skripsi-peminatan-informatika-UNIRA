import {
  int,
  mysqlTable,
  timestamp,
  uniqueIndex,
  varchar,
} from "drizzle-orm/mysql-core";
import { users } from "./users.js";

export const AUTH_PROVIDERS = ["simat"] as const;

export type AuthProviderName = (typeof AUTH_PROVIDERS)[number];

/**
 * Keterkaitan akun Repository dengan identitas dari provider eksternal.
 *
 * Tautan bersifat persisten dan hanya dibuat setelah identitas SIMAT
 * terverifikasi dan disetujui Tendik (atau lewat alur persetujuan akun baru).
 * Password/token provider tidak pernah disimpan di tabel ini.
 */
export const userAuthProviders = mysqlTable(
  "user_auth_providers",
  {
    id: int("id").autoincrement().primaryKey(),
    userId: int("user_id")
      .notNull()
      .references(() => users.id, { onDelete: "cascade" }),
    provider: varchar("provider", { length: 32 }).notNull(),
    providerUserId: varchar("provider_user_id", { length: 64 }).notNull(),
    linkedAt: timestamp("linked_at").notNull().defaultNow(),
    lastVerifiedAt: timestamp("last_verified_at"),
    verifiedBy: int("verified_by").references(() => users.id, {
      onDelete: "set null",
    }),
  },
  (table) => [
    uniqueIndex("uq_user_auth_provider_user").on(
      table.userId,
      table.provider
    ),
    uniqueIndex("uq_user_auth_provider_subject").on(
      table.provider,
      table.providerUserId
    ),
  ]
);
