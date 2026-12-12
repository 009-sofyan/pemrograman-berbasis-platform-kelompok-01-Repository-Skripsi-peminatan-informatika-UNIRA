import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { authService } from "../services/authService";
import type {
  LoginPayload,
  RegisterPayload,
  Role,
  SimatConfigResponse,
  SimatLoginPayload,
  SimatMode,
  User,
} from "../types";
import {
  AUTH_UNAUTHORIZED_EVENT,
  clearSession,
  getStoredUser,
  getToken,
  setStoredUser,
  setToken,
} from "../lib/storage";
import { isForbidden, isUnauthorized } from "../lib/errors";
import {
  applyLocalProfile,
  clearLegacyAvatar,
  saveLocalProfile,
  type ProfilePatch,
} from "../lib/profile";
import { mediaUrl } from "../lib/media";
import { ROLE_META } from "../constants";
import { useToast } from "./ToastContext";
import { LoadingScreen } from "../components/ui/LoadingScreen";

export class RoleMismatchError extends Error {
  readonly expectedRole: Role;
  readonly actualRole: Role;

  constructor(expectedRole: Role, actualRole: Role) {
    super(
      `Akun ini bukan merupakan akun ${ROLE_META[expectedRole].label}. Silakan pilih role yang sesuai.`,
    );
    this.name = "RoleMismatchError";
    this.expectedRole = expectedRole;
    this.actualRole = actualRole;
  }
}

/**
 * Akun SIMAT valid tetapi belum dapat dipakai karena masih menunggu verifikasi
 * Tendik. Bukan kegagalan kredensial, sehingga halaman login menampilkannya
 * sebagai status menunggu, bukan "password salah".
 */
export class SimatPendingError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "SimatPendingError";
  }
}

interface AuthContextValue {
  user: User | null;
  token: string | null;
  initializing: boolean;
  isAuthenticated: boolean;
  login: (payload: LoginPayload) => Promise<User>;
  loginSimat: (payload: SimatLoginPayload) => Promise<User>;
  register: (payload: RegisterPayload) => Promise<string>;
  logout: () => void;
  refreshProfile: () => Promise<void>;
  updateProfile: (patch: ProfilePatch) => User | null;
  uploadAvatar: (file: File) => Promise<string | null>;
  deleteAvatar: () => Promise<void>;
  hasRole: (...roles: Role[]) => boolean;
  simatConfig: SimatConfigResponse | null;
  simatConfigLoading: boolean;
  refreshSimatConfig: () => Promise<void>;
}

const AuthContext = createContext<AuthContextValue | null>(null);

function withResolvedAvatar(user: User): User {
  const legacyLocalAvatar =
    typeof user.avatarUrl === "string" &&
    /^(?:data:|blob:)/i.test(user.avatarUrl);

  return {
    ...user,
    avatarUrl: legacyLocalAvatar ? null : mediaUrl(user.avatarUrl),
  };
}

/**
 * Profil dari `GET /auth/me` tidak memuat mode SIMAT. Pertahankan petunjuk
 * mode dari sesi tersimpan agar label "Terverifikasi" vs "Mode Simulasi"
 * tidak berubah setelah halaman dimuat ulang.
 */
function preserveSimatMode(
  user: User,
  fallbackMode: SimatMode | null | undefined,
): User {
  if (user.authProvider !== "simat" || user.simatMode) return user;

  const fallback = fallbackMode ?? getStoredUser()?.simatMode;
  return fallback ? { ...user, simatMode: fallback } : user;
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const navigate = useNavigate();
  const location = useLocation();
  const toast = useToast();
  const [token, setTokenState] = useState<string | null>(() => getToken());
  const [user, setUser] = useState<User | null>(() => {
    const storedUser = getStoredUser();
    return storedUser ? withResolvedAvatar(applyLocalProfile(storedUser)) : null;
  });
  const [initializing, setInitializing] = useState(() => Boolean(getToken()));
  const [simatConfig, setSimatConfig] = useState<SimatConfigResponse | null>(
    null,
  );
  const [simatConfigLoading, setSimatConfigLoading] = useState(true);

  useEffect(() => {
    const storedUser = getStoredUser();
    if (storedUser) clearLegacyAvatar(storedUser.id);
  }, []);

  const refreshSimatConfig = useCallback(async () => {
    setSimatConfigLoading(true);
    try {
      const config = await authService.getSimatConfig();
      setSimatConfig(config);
    } catch {
      // Konfigurasi yang gagal dimuat diperlakukan sebagai "belum tersedia".
      // Jangan pernah menampilkan pilihan SIMAT tanpa konfirmasi backend.
      setSimatConfig(null);
    } finally {
      setSimatConfigLoading(false);
    }
  }, []);

  useEffect(() => {
    void refreshSimatConfig();
  }, [refreshSimatConfig]);

  useEffect(() => {
    let active = true;
    const currentToken = getToken();

    if (!currentToken) {
      setInitializing(false);
      return;
    }

    authService
      .me()
      .then((response) => {
        if (!active) return;
        const nextUser = preserveSimatMode(
          withResolvedAvatar(applyLocalProfile(response.user)),
          null,
        );
        setUser(nextUser);
        setStoredUser(nextUser);
        setTokenState(currentToken);
      })
      .catch((error: unknown) => {
        if (!active) return;
        if (isUnauthorized(error) || isForbidden(error)) {
          clearSession();
          setUser(null);
          setTokenState(null);
        } else if (!getStoredUser()) {
          clearSession();
          setUser(null);
          setTokenState(null);
        }
      })
      .finally(() => {
        if (active) setInitializing(false);
      });

    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    const handler = (event: Event) => {
      const detail = (event as CustomEvent<{ message?: string }>).detail;
      setUser(null);
      setTokenState(null);
      toast.error(
        "Sesi berakhir",
        detail?.message ?? "Silakan masuk kembali untuk melanjutkan.",
      );
      if (location.pathname !== "/login") {
        navigate("/login?expired=1", { replace: true });
      }
    };

    window.addEventListener(AUTH_UNAUTHORIZED_EVENT, handler);
    return () => window.removeEventListener(AUTH_UNAUTHORIZED_EVENT, handler);
  }, [navigate, location.pathname, toast]);

  const login = useCallback(async (payload: LoginPayload) => {
    const response = await authService.login(payload);

    // Backend sudah menolak role yang tidak cocok. Pengecekan ini menjadi
    // lapisan kedua agar sesi tidak pernah tersimpan untuk role yang salah.
    if (response.user.role !== payload.role) {
      throw new RoleMismatchError(payload.role, response.user.role);
    }

    const nextUser = withResolvedAvatar(
      applyLocalProfile({ ...response.user, simatMode: undefined }),
    );
    setToken(response.token);
    setTokenState(response.token);
    setStoredUser(nextUser);
    setUser(nextUser);
    return nextUser;
  }, []);

  const loginSimat = useCallback(
    async (payload: SimatLoginPayload) => {
      const response = await authService.loginSimat(payload);

      if (!("token" in response) || !response.token || !response.user) {
        throw new SimatPendingError(
          response.message ||
            "Akun SIMAT kamu belum dapat digunakan. Hubungi Tendik.",
        );
      }

      const nextUser = withResolvedAvatar(
        applyLocalProfile({
          ...response.user,
          simatMode: response.user.simatMode ?? simatConfig?.mode,
        }),
      );
      setToken(response.token);
      setTokenState(response.token);
      setStoredUser(nextUser);
      setUser(nextUser);
      return nextUser;
    },
    [simatConfig],
  );

  const register = useCallback(async (payload: RegisterPayload) => {
    const response = await authService.register(payload);
    return response.message;
  }, []);

  const logout = useCallback(() => {
    clearSession();
    setUser(null);
    setTokenState(null);
    toast.info("Berhasil keluar", "Sesi kamu telah diakhiri dengan aman.");
    navigate("/login", { replace: true });
  }, [navigate, toast]);

  const refreshProfile = useCallback(async () => {
    const response = await authService.me();
    const nextUser = preserveSimatMode(
      withResolvedAvatar(applyLocalProfile(response.user)),
      simatConfig?.mode,
    );
    setUser(nextUser);
    setStoredUser(nextUser);
  }, [simatConfig]);

  const updateProfile = useCallback(
    (patch: ProfilePatch) => {
      if (!user) return null;

      // Nama pada sesi SIMAT adalah identitas terverifikasi. Jangan pernah
      // menyimpannya sebagai overlay lokal yang bisa menimpa nama resmi.
      const safePatch: ProfilePatch = user.identityLocked
        ? { ...patch, nama: undefined }
        : patch;
      saveLocalProfile(user.id, safePatch);
      // Gabungkan ulang lewat `applyLocalProfile` agar nama lama yang masih
      // tersimpan tidak ikut menimpa identitas SIMAT saat telepon/bio diubah.
      const nextUser = applyLocalProfile(user);
      setUser(nextUser);
      setStoredUser(nextUser);
      return nextUser;
    },
    [user],
  );

  const uploadAvatar = useCallback(
    async (file: File) => {
      if (!user) throw new Error("Sesi pengguna tidak ditemukan.");
      const response = await authService.uploadAvatar(file);
      const avatarUrl = mediaUrl(response.avatarUrl);
      const nextUser = { ...user, avatarUrl };
      setUser(nextUser);
      setStoredUser(nextUser);
      return avatarUrl;
    },
    [user],
  );

  const deleteAvatar = useCallback(async () => {
    if (!user) throw new Error("Sesi pengguna tidak ditemukan.");
    await authService.deleteAvatar();
    const nextUser = { ...user, avatarUrl: null };
    setUser(nextUser);
    setStoredUser(nextUser);
  }, [user]);

  const hasRole = useCallback(
    (...roles: Role[]) => {
      if (!user) return false;
      return roles.includes(user.role);
    },
    [user],
  );

  const value = useMemo<AuthContextValue>(
    () => ({
      user,
      token,
      initializing,
      isAuthenticated: Boolean(user && token),
      login,
      loginSimat,
      register,
      logout,
      refreshProfile,
      updateProfile,
      uploadAvatar,
      deleteAvatar,
      hasRole,
      simatConfig,
      simatConfigLoading,
      refreshSimatConfig,
    }),
    [
      user,
      token,
      initializing,
      login,
      loginSimat,
      register,
      logout,
      refreshProfile,
      updateProfile,
      uploadAvatar,
      deleteAvatar,
      hasRole,
      simatConfig,
      simatConfigLoading,
      refreshSimatConfig,
    ],
  );

  if (initializing) {
    return <LoadingScreen label="Memverifikasi sesi kamu…" />;
  }

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthContextValue {
  const context = useContext(AuthContext);
  if (!context) {
    throw new Error("useAuth harus dipakai di dalam AuthProvider");
  }
  return context;
}
