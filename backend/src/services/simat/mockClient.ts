import {
  SimatError,
  type SimatClient,
  type SimatProfile,
  type SimatTokens,
} from "./types.js";

/**
 * Nilai program studi yang dipakai akun fiktif. Saat menjalankan mode mock,
 * set `SIMAT_PRODI_INFORMATIKA=INFORMATIKA-MOCK` agar akun fiktif diterima.
 */
export const MOCK_INFORMATIKA_PRODI = "INFORMATIKA-MOCK";

export interface MockSimatAccount {
  nim: string;
  password: string;
  nama: string;
  email: string;
  prodi: string;
  status: string;
  type?: string;
  thumbnail?: string;
}

/**
 * Data fiktif untuk pengembangan lokal. Semua NIM, nama, email, dan password
 * di bawah ini adalah rekaan dan tidak merujuk ke orang sungguhan.
 */
export const DEFAULT_MOCK_ACCOUNTS: readonly MockSimatAccount[] = [
  // Akun khusus pengujian web lokal (Stage 1). NIM memakai awalan tahun 2024
  // agar halaman profil menampilkan angkatan yang wajar.
  {
    nim: "2024000001",
    password: "MockPass#2024",
    nama: "Raka Fiktif Pratama",
    email: "fiktif.informatika@example.test",
    prodi: MOCK_INFORMATIKA_PRODI,
    status: "aktif",
    type: "mhs",
  },
  {
    nim: "2099000001",
    password: "MockPass#1",
    nama: "Mahasiswa Fiktif Satu",
    email: "fiktif.satu@example.test",
    prodi: MOCK_INFORMATIKA_PRODI,
    status: "aktif",
    type: "mhs",
  },
  {
    nim: "2099000002",
    password: "MockPass#2",
    nama: "Mahasiswa Fiktif Dua",
    email: "fiktif.dua@example.test",
    prodi: "SISTEM-INFORMASI-MOCK",
    status: "aktif",
    type: "mhs",
  },
  {
    nim: "2099000003",
    password: "MockPass#3",
    nama: "Mahasiswa Fiktif Tiga",
    email: "fiktif.tiga@example.test",
    prodi: MOCK_INFORMATIKA_PRODI,
    status: "nonaktif",
    type: "mhs",
  },
  {
    nim: "2099000004",
    password: "MockPass#4",
    nama: "Pengguna Fiktif Non-Mahasiswa",
    email: "fiktif.dosen@example.test",
    prodi: MOCK_INFORMATIKA_PRODI,
    status: "aktif",
    type: "dosen",
  },
];

const TOKEN_PREFIX = "mock-access:";

/**
 * Klien SIMAT tiruan untuk pengembangan dan pengujian. Tidak melakukan
 * koneksi jaringan sama sekali.
 */
export class MockSimatClient implements SimatClient {
  private readonly accounts: readonly MockSimatAccount[];

  constructor(accounts: readonly MockSimatAccount[] = DEFAULT_MOCK_ACCOUNTS) {
    this.accounts = accounts;
  }

  async requestToken(nim: string, password: string): Promise<SimatTokens> {
    const akun = this.findByNim(nim);

    if (!akun || akun.password !== password) {
      throw new SimatError(
        "invalid_credentials",
        401,
        "NIM atau password SIMAT salah."
      );
    }

    return { accessToken: `${TOKEN_PREFIX}${akun.nim}` };
  }

  async fetchProfile(accessToken: string): Promise<SimatProfile> {
    if (!accessToken.startsWith(TOKEN_PREFIX)) {
      throw new SimatError(
        "invalid_credentials",
        401,
        "Sesi SIMAT tidak valid. Silakan coba lagi."
      );
    }

    const nim = accessToken.slice(TOKEN_PREFIX.length);
    const akun = this.findByNim(nim);

    if (!akun) {
      throw new SimatError(
        "invalid_credentials",
        401,
        "Sesi SIMAT tidak valid. Silakan coba lagi."
      );
    }

    return this.toProfile(akun);
  }

  private findByNim(nim: string): MockSimatAccount | undefined {
    const target = nim.trim();
    return this.accounts.find((akun) => akun.nim === target);
  }

  private toProfile(akun: MockSimatAccount): SimatProfile {
    const profile: SimatProfile = {
      nim: akun.nim,
      nama: akun.nama,
      email: akun.email,
      prodi: akun.prodi,
      status: akun.status,
      type: akun.type ?? "mhs",
    };

    return akun.thumbnail
      ? { ...profile, thumbnail: akun.thumbnail }
      : profile;
  }
}
