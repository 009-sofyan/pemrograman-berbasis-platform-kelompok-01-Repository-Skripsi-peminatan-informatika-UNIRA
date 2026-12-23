import { z } from "zod";
import { SKRIPSI_STATUS_VALUES } from "../constants/skripsiStatus.js";

export { SKRIPSI_STATUS_VALUES };

export const PEMINATAN_VALUES = [
    "Business Intelligence",
    "Smart Agriculture",
] as const;

export const ROLE_VALUES = ["mahasiswa", "kaprodi", "tendik"] as const;

export const ACCOUNT_STATUS_VALUES = [
    "ACTIVE",
    "PENDING_VERIFICATION",
    "REJECTED",
] as const;

export const SIMAT_LINK_REQUEST_STATUS_VALUES = [
    "PENDING",
    "APPROVED",
    "REJECTED",
] as const;

export const PASSWORD_MAX_BYTES = 72;

const currentYear = new Date().getFullYear();

function requiredString(label: string, min: number, max: number) {
    return z
        .string({ error: `${label} wajib diisi` })
        .trim()
        .min(min, `${label} minimal ${min} karakter`)
        .max(max, `${label} maksimal ${max} karakter`);
}

function optionalQueryNumber(schema: z.ZodType<number, unknown>) {
    return z.preprocess(
        (value) =>
            value === "" || value === undefined ? undefined : value,
        schema.optional()
    );
}

export const emailSchema = z
    .string({ error: "Email wajib diisi" })
    .trim()
    .toLowerCase()
    .min(1, "Email wajib diisi")
    .max(100, "Email maksimal 100 karakter")
    .email("Format email tidak valid");

export const passwordRegistrationSchema = z
    .string({ error: "Password wajib diisi" })
    .min(8, "Password minimal 8 karakter")
    .refine(
        (value) => Buffer.byteLength(value, "utf8") <= PASSWORD_MAX_BYTES,
        `Password maksimal ${PASSWORD_MAX_BYTES} byte`
    )
    .refine(
        (value) => value.trim().length > 0,
        "Password tidak boleh hanya berisi spasi"
    );

// Login tidak menerapkan minimum 8 karakter agar akun lama dengan password
// pendek tetap dapat masuk. Batas bcrypt tetap wajib dipatuhi.
export const passwordLoginSchema = z
    .string({ error: "Password wajib diisi" })
    .min(1, "Password wajib diisi")
    .refine(
        (value) => Buffer.byteLength(value, "utf8") <= PASSWORD_MAX_BYTES,
        `Password maksimal ${PASSWORD_MAX_BYTES} byte`
    );

/**
 * Registrasi publik sengaja tidak memakai .strict(): role, status, atau field
 * lain dari body tidak boleh memengaruhi akun yang dibuat. Nilai yang tidak
 * dikenal dibuang, sedangkan NIM/prodi hanya disimpan sebagai klaim awal.
 */
export const registerSchema = z.object({
    nama: requiredString("Nama", 2, 100),
    email: emailSchema,
    password: passwordRegistrationSchema,
    nim: z
        .string({ error: "NIM harus berupa teks" })
        .trim()
        .regex(/^\d{5,20}$/, "NIM harus terdiri dari 5-20 digit angka")
        .optional(),
    programStudi: requiredString("Program studi", 2, 100).optional(),
});

export const loginSchema = z
    .object({
        email: emailSchema,
        password: passwordLoginSchema,
        // Role hanya dipakai untuk mencocokkan tab login yang dipilih.
        // Otorisasi tetap memakai role dari database setelah autentikasi.
        role: z
            .enum(ROLE_VALUES, {
                error: "Role harus mahasiswa, kaprodi, atau tendik",
            })
            .optional(),
    })
    .strict();

/**
 * Login SIMAT hanya menerima NIM dan password. Password tidak pernah disimpan
 * maupun dicatat; validasi hanya membatasi ukuran payload.
 */
export const simatLoginSchema = z
    .object({
        nim: z
            .string({ error: "NIM wajib diisi" })
            .trim()
            .regex(/^\d{5,20}$/, "NIM harus terdiri dari 5-20 digit angka"),
        password: z
            .string({ error: "Password SIMAT wajib diisi" })
            .min(1, "Password SIMAT wajib diisi")
            .max(256, "Password SIMAT terlalu panjang"),
    })
    .strict();

export const idParamSchema = z.object({
    id: z
        .string({ error: "ID tidak valid" })
        .regex(/^\d+$/, "ID tidak valid")
        .refine((value) => {
            const parsed = Number(value);
            return (
                Number.isSafeInteger(parsed) &&
                parsed > 0 &&
                parsed <= 2_147_483_647
            );
        }, "ID tidak valid"),
});

export const createMahasiswaSchema = z
    .object({
        email: emailSchema,
        nim: z
            .string({ error: "NIM wajib diisi" })
            .trim()
            .regex(/^\d{5,20}$/, "NIM harus terdiri dari 5-20 digit angka"),
        programStudi: requiredString("Program studi", 2, 100),
    })
    .strict();

export const updateMahasiswaSchema = z
    .object({
        nama: requiredString("Nama", 2, 100),
        email: emailSchema,
        nim: z
            .string({ error: "NIM wajib diisi" })
            .trim()
            .regex(/^\d{5,20}$/, "NIM harus terdiri dari 5-20 digit angka"),
        programStudi: requiredString("Program studi", 2, 100),
        // Data lama dapat berisi nilai peminatan di luar dua pilihan resmi
        // (mis. "Smart Algiculture"). Nilai tersebut tetap harus berupa teks
        // dengan panjang wajar agar tendik tidak kehilangan kemampuan
        // memperbarui data lama. Pilihan mahasiswa tetap dibatasi enumerasi
        // pada pilihPeminatanSchema.
        peminatan: z
            .string({ error: "Peminatan harus berupa teks" })
            .trim()
            .max(100, "Peminatan maksimal 100 karakter")
            .nullable()
            .optional(),
    })
    .strict();

export const pilihPeminatanSchema = z
    .object({
        peminatan: z.enum(PEMINATAN_VALUES, {
            error: "Peminatan harus Business Intelligence atau Smart Agriculture",
        }),
    })
    .strict();

const tahunSkripsiSchema = z.coerce
    .number({ error: "Tahun skripsi wajib diisi" })
    .int("Tahun skripsi harus bilangan bulat")
    .min(1900, "Tahun skripsi minimal 1900")
    .max(currentYear, `Tahun skripsi maksimal ${currentYear}`);

export const createSkripsiSchema = z
    .object({
        judul: requiredString("Judul skripsi", 5, 255),
        abstrak: z
            .string({ error: "Abstrak harus berupa teks" })
            .trim()
            .max(3000, "Abstrak maksimal 3000 karakter")
            .nullable()
            .optional(),
        tahun: tahunSkripsiSchema,
    })
    .strict();

export const updateSkripsiSchema = z
    .object({
        judul: requiredString("Judul skripsi", 5, 255).optional(),
        abstrak: z
            .string({ error: "Abstrak harus berupa teks" })
            .trim()
            .max(3000, "Abstrak maksimal 3000 karakter")
            .nullable()
            .optional(),
        tahun: tahunSkripsiSchema.optional(),
    })
    .strict()
    .refine(
        (value) => Object.keys(value).length > 0,
        "Tidak ada data skripsi yang diubah"
    );

const searchQuerySchema = z
    .string({ error: "Kata kunci pencarian harus berupa teks" })
    .trim()
    .max(100, "Kata kunci pencarian maksimal 100 karakter")
    .optional();

const tahunQuerySchema = optionalQueryNumber(
    z.coerce
        .number({ error: "Filter tahun harus berupa angka" })
        .int("Filter tahun harus bilangan bulat")
        .min(1900, "Filter tahun minimal 1900")
        .max(currentYear, `Filter tahun maksimal ${currentYear}`)
);

const pageQuerySchema = optionalQueryNumber(
    z.coerce
        .number({ error: "Halaman harus berupa angka" })
        .int("Halaman harus bilangan bulat")
        .min(1, "Halaman minimal 1")
        .max(100_000, "Halaman terlalu besar")
);

const limitQuerySchema = optionalQueryNumber(
    z.coerce
        .number({ error: "Limit harus berupa angka" })
        .int("Limit harus bilangan bulat")
        .min(1, "Limit minimal 1")
        .max(100, "Limit maksimal 100")
);

export const skripsiListQuerySchema = z
    .object({
        search: searchQuerySchema,
        tahun: tahunQuerySchema,
        programStudi: z
            .string({ error: "Program studi harus berupa teks" })
            .trim()
            .max(100, "Filter program studi maksimal 100 karakter")
            .optional(),
        peminatan: z
            .string({ error: "Peminatan harus berupa teks" })
            .trim()
            .max(100, "Filter peminatan maksimal 100 karakter")
            .optional(),
        page: pageQuerySchema,
        limit: limitQuerySchema,
    })
    .strict();

export const tendikRegistrationQuerySchema = z
    .object({
        status: z
            .enum(ACCOUNT_STATUS_VALUES, {
                error: "Status akun tidak valid",
            })
            .optional(),
        q: searchQuerySchema,
        page: pageQuerySchema,
        limit: limitQuerySchema,
    })
    .strict();

export const VERIFICATION_QUEUE_CATEGORY_VALUES = [
    "SEMUA",
    "LOKAL",
    "SIMAT",
] as const;

export const tendikVerificationQueueQuerySchema = z
    .object({
        kategori: z
            .enum(VERIFICATION_QUEUE_CATEGORY_VALUES, {
                error: "Kategori antrean tidak valid",
            })
            .optional(),
        status: z
            .enum(ACCOUNT_STATUS_VALUES, {
                error: "Status verifikasi tidak valid",
            })
            .optional(),
        q: searchQuerySchema,
        page: pageQuerySchema,
        limit: limitQuerySchema,
    })
    .strict();

export const tendikSimatLinkQuerySchema = z
    .object({
        status: z
            .enum(SIMAT_LINK_REQUEST_STATUS_VALUES, {
                error: "Status permintaan tautan tidak valid",
            })
            .optional(),
        q: searchQuerySchema,
        page: pageQuerySchema,
        limit: limitQuerySchema,
    })
    .strict();

export const approveRegistrationSchema = z
    .object({
        nim: z
            .string({ error: "NIM wajib diisi" })
            .trim()
            .regex(/^\d{5,20}$/, "NIM harus terdiri dari 5-20 digit angka"),
        // Nama field mengikuti kontrak yang sudah dipakai frontend. "prodi"
        // diterima sebagai alias agar endpoint tetap ramah integrasi.
        programStudi: requiredString("Program studi", 2, 100).optional(),
        prodi: requiredString("Program studi", 2, 100).optional(),
    })
    .strict()
    .refine((value) => Boolean(value.programStudi ?? value.prodi), {
        message: "Program studi wajib diisi",
        path: ["programStudi"],
    })
    .transform((value) => ({
        nim: value.nim,
        programStudi: (value.programStudi ?? value.prodi) as string,
    }));

export const rejectRegistrationSchema = z
    .object({
        alasan: requiredString("Alasan penolakan", 3, 500),
    })
    .strict();

/**
 * Alasan penolakan skripsi bersifat opsional agar klien lama yang mengirim
 * body kosong tetap bekerja. Bila diisi, alasan disimpan untuk ditampilkan
 * pada kartu status mahasiswa.
 */
export const rejectSkripsiSchema = z.preprocess(
    (value) => (value === undefined ? {} : value),
    z
        .object({
            alasan: requiredString("Alasan penolakan", 3, 500).optional(),
        })
        .strict()
);

/**
 * Endpoint yang tidak menerima query/body tetap divalidasi agar properti
 * tambahan tidak diam-diam diabaikan. Body kosong dari PATCH tanpa payload
 * tetap diterima.
 */
export const emptyQuerySchema = z
    .object({})
    .strict();

export const emptyBodySchema = z.preprocess(
    (value) => (value === undefined ? {} : value),
    z.object({}).strict()
);

export type RegisterInput = z.infer<typeof registerSchema>;
export type LoginInput = z.infer<typeof loginSchema>;
export type SimatLoginInput = z.infer<typeof simatLoginSchema>;
export type CreateMahasiswaInput = z.infer<typeof createMahasiswaSchema>;
export type UpdateMahasiswaInput = z.infer<typeof updateMahasiswaSchema>;
export type PilihPeminatanInput = z.infer<typeof pilihPeminatanSchema>;
export type CreateSkripsiInput = z.infer<typeof createSkripsiSchema>;
export type UpdateSkripsiInput = z.infer<typeof updateSkripsiSchema>;
export type SkripsiListQuery = z.infer<typeof skripsiListQuerySchema>;
export type TendikRegistrationQuery = z.infer<
    typeof tendikRegistrationQuerySchema
>;
export type TendikVerificationQueueQuery = z.infer<
    typeof tendikVerificationQueueQuerySchema
>;
export type TendikSimatLinkQuery = z.infer<
    typeof tendikSimatLinkQuerySchema
>;
export type ApproveRegistrationInput = z.infer<
    typeof approveRegistrationSchema
>;
export type RejectRegistrationInput = z.infer<
    typeof rejectRegistrationSchema
>;
