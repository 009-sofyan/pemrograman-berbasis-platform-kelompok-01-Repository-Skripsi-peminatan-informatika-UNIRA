import type { SkripsiStatus } from "../constants/skripsiStatus";

export type { SkripsiStatus };

export type Role = "mahasiswa" | "kaprodi" | "tendik";

export type PeminatanValue = string | null;

export type AuthProvider = "local" | "simat";
export type SimatMode = "mock" | "http";
export type AvatarSource = "local" | "simat";

export interface User {
  id: number;
  nama: string;
  email: string;
  role: Role;
  createdAt?: string | null;
  telepon?: string;
  bio?: string;
  avatarUrl?: string | null;
  /** Email akun Repository (dipakai untuk login lokal). */
  accountEmail?: string;
  nim?: string | null;
  programStudi?: string | null;
  angkatan?: string | null;
  statusAkademik?: string | null;
  peminatan?: PeminatanValue;
  avatarSource?: AvatarSource | null;
  /** Foto SIMAT yang sudah melewati validasi backend. */
  simatPhotoUrl?: string | null;
  authProvider?: AuthProvider;
  /** Identitas berasal dari autentikasi SIMAT yang sudah diverifikasi. */
  simatVerified?: boolean;
  /** Identitas akademik berasal dari SIMAT dan tidak boleh diubah lokal. */
  identityLocked?: boolean;
  /**
   * Mode SIMAT yang dipakai saat sesi dibuat. Hanya petunjuk tampilan agar
   * label "Terverifikasi" tidak dipakai pada mode simulasi.
   */
  simatMode?: SimatMode;
}

export interface LoginPayload {
  email: string;
  password: string;
  role: Role;
}

export interface SimatLoginPayload {
  nim: string;
  password: string;
}

export interface SimatConfigResponse {
  enabled: boolean;
  mode: SimatMode;
  prodiConfigured: boolean;
}

export interface SimatPendingResponse {
  message: string;
  pending: true;
}

export type SimatLoginResponse = AuthResponse | SimatPendingResponse;

export interface RegisterPayload {
  nama: string;
  email: string;
  password: string;
}

export interface AuthResponse {
  message: string;
  token: string;
  user: User;
}

export interface RegisterResponse {
  message: string;
}

export interface ProfileResponse {
  message: string;
  user: User;
}

export interface Skripsi {
  id: number;
  judul: string;
  abstrak: string | null;
  tahun: number;
  fileUrl: string | null;
  coverUrl?: string | null;
  cover_url?: string | null;
  updatedAt?: string | null;
  status: SkripsiStatus;
  createdAt: string | null;
  mahasiswaId: number;
  nim: string;
  programStudi: string;
  peminatan: PeminatanValue;
  namaMahasiswa?: string;
  avatarUrl?: string | null;
  emailMahasiswa?: string;
  rejectionReason?: string | null;
  reviewerName?: string | null;
  reviewedAt?: string | null;
  submittedAt?: string | null;
  submissionDate?: string | null;
  pdfFileName?: string | null;
  pdfSize?: number | null;
}

export interface MySkripsiResponse {
  message: string;
  data: Skripsi | null;
}

export interface ReviseSkripsiPayload {
  judul?: string;
  abstrak?: string | null;
  tahun?: number;
}

export interface ReviseSkripsiResponse {
  message: string;
  id: number;
  status: SkripsiStatus;
}

export interface SkripsiListResponse {
  message: string;
  total: number;
  data: Skripsi[];
}

export interface SkripsiDetailResponse {
  message: string;
  data: Skripsi;
}

export interface SkripsiListParams {
  search?: string;
  tahun?: string;
  programStudi?: string;
  peminatan?: string;
}

export interface CreateSkripsiPayload {
  judul: string;
  abstrak?: string;
  tahun: number;
}

export interface CreateSkripsiResponse {
  message: string;
  id: number;
}

export interface UploadSkripsiResponse {
  message: string;
  fileUrl: string;
}

export interface SkripsiCoverResponse {
  message: string;
  coverUrl: string | null;
}

export interface AvatarResponse {
  message: string;
  avatarUrl: string | null;
}

export interface SimpleMessageResponse {
  message: string;
}

export interface Mahasiswa {
  id: number;
  userId: number;
  nama: string;
  email: string;
  nim: string;
  programStudi: string;
  peminatan: PeminatanValue;
}

export interface MahasiswaListResponse {
  message: string;
  total: number;
  data: Mahasiswa[];
}

export interface MahasiswaDetailResponse {
  message: string;
  data: Mahasiswa;
}

export interface CreateMahasiswaPayload {
  email: string;
  nim: string;
  programStudi: string;
}

export interface UpdateMahasiswaPayload {
  nama: string;
  email: string;
  nim: string;
  programStudi: string;
  peminatan?: string | null;
}

export interface PengajuanListResponse {
  message: string;
  total: number;
  data: Skripsi[];
}

export interface StatusCount {
  status: SkripsiStatus;
  total: number;
}

export interface PeminatanCount {
  peminatan: PeminatanValue;
  total: number;
}

export interface DashboardResponse {
  message: string;
  totalMahasiswa: number;
  totalSkripsi: number;
  statusskripsi: StatusCount[];
  peminatanMahasiswa: PeminatanCount[];
}

export interface PemetaanAngkatan {
  angkatan: string;
  totalMahasiswa: number;
  bi: number;
  sa: number;
  belumMemilih: number;
  lainnya: number;
}

export interface PemetaanResponse {
  message: string;
  totalMahasiswa: number;
  totalMemilih: number;
  data: {
    peminatan: PeminatanValue;
    totalMahasiswa: number;
  }[];
  byAngkatan: PemetaanAngkatan[];
}

export interface PilihPeminatanPayload {
  peminatan: "Business Intelligence" | "Smart Agriculture";
}

export interface PilihPeminatanResponse {
  message: string;
  peminatan: string;
}

export interface PeminatanSaya {
  id: number;
  nim: string;
  programStudi: string;
  peminatan: PeminatanValue;
}

export interface PeminatanSayaResponse {
  message: string;
  data: PeminatanSaya;
}

export type AccountStatus = "ACTIVE" | "PENDING_VERIFICATION" | "REJECTED";

export interface RegistrationItem {
  id: number;
  nama: string;
  email: string;
  nimClaim: string | null;
  programStudiClaim: string | null;
  createdAt: string | null;
  status: AccountStatus;
  verifiedAt: string | null;
  rejectReason: string | null;
}

export interface RegistrationListParams {
  status?: AccountStatus;
  q?: string;
  page?: number;
  limit?: number;
}

export interface RegistrationListResponse {
  message: string;
  data: RegistrationItem[];
  total: number;
  page: number;
  limit: number;
  counts: Record<AccountStatus, number>;
}

export interface ApproveRegistrationPayload {
  nim: string;
  programStudi: string;
}

export interface RejectRegistrationPayload {
  alasan: string;
}
