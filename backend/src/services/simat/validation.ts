import type { SimatConfig } from "../../config/simat.js";
import {
  SIMAT_IDENTITY_MESSAGE,
  SimatError,
  type SimatProfile,
} from "./types.js";

const NIM_PATTERN = /^\d{5,20}$/;

function normalize(value: string): string {
  return value.trim().toLowerCase();
}

/**
 * Memvalidasi profil SIMAT sebelum akun Repository disentuh.
 *
 * Semua penolakan memakai pesan publik yang aman dan tidak memuat token atau
 * data sensitif. Aturan prodi dan status berasal dari environment sehingga
 * tidak ada kode/nilai yang diasumsikan di dalam kode.
 */
export function validateSimatProfile(
  profile: SimatProfile,
  inputNim: string,
  config: SimatConfig
): void {
  if (config.prodiInformatika.length === 0) {
    throw new SimatError(
      "config",
      503,
      "Program studi Informatika untuk SIMAT belum dikonfigurasi."
    );
  }

  // Tipe akun resmi wajib dikonfirmasi. Nilai kosong berarti konfigurasi
  // belum lengkap dan login harus nonaktif (fail-closed).
  if (!config.expectedType) {
    throw new SimatError(
      "config",
      503,
      "Tipe akun SIMAT yang diizinkan belum dikonfigurasi."
    );
  }

  if (normalize(profile.type) !== normalize(config.expectedType)) {
    throw new SimatError(
      "forbidden",
      403,
      "Akun SIMAT ini bukan akun mahasiswa sehingga tidak dapat login."
    );
  }

  const nimProfil = profile.nim.trim();
  const nimInput = inputNim.trim();

  if (!NIM_PATTERN.test(nimProfil) || nimProfil !== nimInput) {
    throw new SimatError(
      "malformed",
      502,
      SIMAT_IDENTITY_MESSAGE
    );
  }

  // Batas kolom database: users.nama dan users.email varchar(100).
  // Tolak lebih awal agar tidak berakhir sebagai error database 500.
  if (profile.nama.length > 100 || profile.email.length > 100) {
    throw new SimatError(
      "malformed",
      502,
      SIMAT_IDENTITY_MESSAGE
    );
  }

  const prodi = normalize(profile.prodi);
  const prodiDiizinkan = config.prodiInformatika.map(normalize);

  if (!prodiDiizinkan.includes(prodi)) {
    throw new SimatError(
      "forbidden",
      403,
      "Hanya mahasiswa Program Studi Informatika yang dapat login melalui SIMAT."
    );
  }

  const statusDiizinkan = config.allowedStatuses.map(normalize);

  // Daftar status kosong berarti konfigurasi belum lengkap, bukan izin untuk
  // menerima semua status. Login harus berhenti (fail-closed).
  if (statusDiizinkan.length === 0) {
    throw new SimatError(
      "config",
      503,
      "Status akademik yang diizinkan untuk SIMAT belum dikonfigurasi."
    );
  }

  if (!statusDiizinkan.includes(normalize(profile.status))) {
    throw new SimatError(
      "forbidden",
      403,
      "Status akademik kamu tidak mengizinkan login melalui SIMAT."
    );
  }
}
