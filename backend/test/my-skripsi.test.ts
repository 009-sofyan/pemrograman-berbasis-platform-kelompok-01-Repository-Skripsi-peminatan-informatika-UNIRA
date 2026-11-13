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

interface UserRow {
    id: number;
    email: string;
    role: "mahasiswa" | "kaprodi" | "tendik";
}

interface InsertResult {
    insertId: number;
}

let app: express.Express;
let pool: {
    query: (
        sql: string,
        values?: unknown[]
    ) => Promise<[unknown, unknown]>;
    end: () => Promise<void>;
};

let emptyUser: UserRow;
let filledUser: UserRow;
let emptyUserId = 0;
let filledUserId = 0;
let emptyMahasiswaId = 0;
let filledMahasiswaId = 0;
let approvedId = 0;
let draftId = 0;

function authHeader(user: UserRow): string {
    return `Bearer ${jwt.sign(
        {
            id: user.id,
            email: user.email,
            role: user.role,
        },
        process.env.JWT_SECRET as string,
        {
            algorithm: "HS256",
            expiresIn: "10m",
        }
    )}`;
}

before(async () => {
    app = (await import("../src/app.js")).default;
    const dbModule = await import("../src/db/index.js");
    pool = dbModule.pool as unknown as typeof pool;

    const suffix = crypto.randomBytes(6).toString("hex");
    const passwordHash = await bcrypt.hash("MySkripsiTest123!", 4);

    const emptyEmail = `my-skripsi-empty-${suffix}@example.com`;
    const filledEmail = `my-skripsi-filled-${suffix}@example.com`;

    const [emptyInsert] = (await pool.query(
        "INSERT INTO users (nama, email, password, role) VALUES (?, ?, ?, 'mahasiswa')",
        ["My Skripsi Empty", emptyEmail, passwordHash]
    )) as [InsertResult, unknown];
    emptyUserId = emptyInsert.insertId;
    emptyUser = {
        id: emptyUserId,
        email: emptyEmail,
        role: "mahasiswa",
    };

    const [filledInsert] = (await pool.query(
        "INSERT INTO users (nama, email, password, role) VALUES (?, ?, ?, 'mahasiswa')",
        ["My Skripsi Filled", filledEmail, passwordHash]
    )) as [InsertResult, unknown];
    filledUserId = filledInsert.insertId;
    filledUser = {
        id: filledUserId,
        email: filledEmail,
        role: "mahasiswa",
    };

    const [emptyMahasiswa] = (await pool.query(
        "INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan) VALUES (?, ?, ?, NULL)",
        [
            emptyUserId,
            `8${crypto.randomInt(100000000, 999999999)}`,
            "Informatika",
        ]
    )) as [InsertResult, unknown];
    emptyMahasiswaId = emptyMahasiswa.insertId;

    const [filledMahasiswa] = (await pool.query(
        "INSERT INTO mahasiswa (user_id, nim, program_studi, peminatan) VALUES (?, ?, ?, NULL)",
        [
            filledUserId,
            `8${crypto.randomInt(100000000, 999999999)}`,
            "Informatika",
        ]
    )) as [InsertResult, unknown];
    filledMahasiswaId = filledMahasiswa.insertId;

    const year = new Date().getFullYear();

    const [approvedInsert] = (await pool.query(
        "INSERT INTO skripsi (mahasiswa_id, judul, tahun, status) VALUES (?, ?, ?, 'disetujui')",
        [filledMahasiswaId, "Skripsi Lama Disetujui", year]
    )) as [InsertResult, unknown];
    approvedId = approvedInsert.insertId;

    // Baris yang lebih baru tetapi masih draft tidak boleh menutupi skripsi
    // yang sudah disetujui saat memilih pengajuan aktif.
    const [draftInsert] = (await pool.query(
        "INSERT INTO skripsi (mahasiswa_id, judul, tahun, status) VALUES (?, ?, ?, 'draft')",
        [filledMahasiswaId, "Draft Baru Tanpa Status Final", year]
    )) as [InsertResult, unknown];
    draftId = draftInsert.insertId;
});

after(async () => {
    try {
        if (pool && (approvedId > 0 || draftId > 0)) {
            await pool.query(
                "DELETE FROM skripsi WHERE id IN (?, ?)",
                [approvedId, draftId]
            );
        }

        if (
            pool &&
            (emptyMahasiswaId > 0 || filledMahasiswaId > 0)
        ) {
            await pool.query(
                "DELETE FROM mahasiswa WHERE id IN (?, ?)",
                [emptyMahasiswaId, filledMahasiswaId]
            );
        }

        if (pool && (emptyUserId > 0 || filledUserId > 0)) {
            await pool.query(
                "DELETE FROM users WHERE id IN (?, ?)",
                [emptyUserId, filledUserId]
            );
        }
    } finally {
        if (pool) await pool.end();
    }
});

test("GET /api/skripsi/saya mengembalikan null untuk akun tanpa skripsi", async () => {
    const res = await request(app)
        .get("/api/skripsi/saya")
        .set("Authorization", authHeader(emptyUser));

    assert.equal(res.status, 200);
    assert.equal(res.body.data, null);
});

test("GET /api/skripsi/saya memilih skripsi disetujui dari beberapa baris", async () => {
    const res = await request(app)
        .get("/api/skripsi/saya")
        .set("Authorization", authHeader(filledUser));

    assert.equal(res.status, 200);
    assert.equal(res.body.data?.id, approvedId);
    assert.equal(res.body.data?.status, "disetujui");
    assert.equal(res.body.data?.judul, "Skripsi Lama Disetujui");
    assert.equal(res.body.data?.rejectionReason, null);
});
