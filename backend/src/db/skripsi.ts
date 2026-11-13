
import {
    int,
    mysqlEnum,
    mysqlTable,
    text,
    timestamp,
    varchar,
} from "drizzle-orm/mysql-core";
import { SKRIPSI_STATUS_VALUES } from "../constants/skripsiStatus.js";
import { mahasiswa } from "./mahasiswa.js";

export const skripsi = mysqlTable("skripsi", {
    id: int("id").autoincrement().primaryKey(),

    mahasiswaId: int("mahasiswa_id")
        .notNull()
        .references(() => mahasiswa.id, {
            onDelete: "cascade",
        }),

    judul: varchar("judul", { length: 255 }).notNull(),

    abstrak: text("abstrak"),

    tahun: int("tahun").notNull(),

    fileUrl: varchar("file_url", { length: 500 }),

    coverUrl: varchar("cover_url", { length: 500 }),

    status: mysqlEnum("status", SKRIPSI_STATUS_VALUES)
        .notNull()
        .default("draft"),

    rejectReason: varchar("reject_reason", { length: 500 }),

    reviewedBy: int("reviewed_by"),

    reviewedAt: timestamp("reviewed_at"),

    submittedAt: timestamp("submitted_at"),

    createdAt: timestamp("created_at").defaultNow(),
});
