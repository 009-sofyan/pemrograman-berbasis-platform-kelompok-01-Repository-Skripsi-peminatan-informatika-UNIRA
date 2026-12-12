/**
 * Tipe dan error untuk klien SIMAT.
 *
 * Profil hanya memuat field minimum yang dibutuhkan untuk login: NIM, nama,
 * email, program studi, status akademik, tipe akun, dan (opsional) foto.
 * Tidak ada password atau token yang menjadi bagian dari tipe profil.
 */

export interface SimatTokens {
  accessToken: string;
  refreshToken?: string;
}

export interface SimatProfile {
  nim: string;
  nama: string;
  email: string;
  prodi: string;
  status: string;
  type: string;
  thumbnail?: string;
}

export interface SimatClient {
  requestToken(nim: string, password: string): Promise<SimatTokens>;
  fetchProfile(accessToken: string): Promise<SimatProfile>;
}

/**
 * Pesan tunggal untuk kegagalan verifikasi identitas. Detail teknis tidak
 * dibedakan agar tidak membocorkan isi respons SIMAT.
 */
export const SIMAT_IDENTITY_MESSAGE =
  "Identitas pengguna tidak dapat diverifikasi melalui UNIRA.";

export type SimatErrorKind =
  | "invalid_credentials"
  | "forbidden"
  | "unavailable"
  | "malformed"
  | "config";

/**
 * `publicMessage` aman ditampilkan ke pengguna dan tidak pernah memuat
 * password, token, atau detail internal SIMAT.
 */
export class SimatError extends Error {
  readonly kind: SimatErrorKind;
  readonly statusCode: number;
  readonly publicMessage: string;
  /**
   * Kode diagnosa aman untuk operator/log, misalnya `origin=api
   * api_status=403`. Tidak pernah memuat password, token, atau body mentah,
   * sehingga boleh dicatat saat menyelidiki penolakan akses.
   */
  readonly diagnostic: string | null;

  constructor(
    kind: SimatErrorKind,
    statusCode: number,
    publicMessage: string,
    diagnostic?: string
  ) {
    super(publicMessage);
    this.name = "SimatError";
    this.kind = kind;
    this.statusCode = statusCode;
    this.publicMessage = publicMessage;
    this.diagnostic = diagnostic ?? null;
  }
}
