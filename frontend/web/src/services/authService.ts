import { api, publicApi } from "../lib/api";
import type {
  AuthResponse,
  AvatarResponse,
  LoginPayload,
  ProfileResponse,
  RegisterPayload,
  RegisterResponse,
  SimatConfigResponse,
  SimatLoginPayload,
  SimatLoginResponse,
} from "../types";

export const authService = {
  async login(payload: LoginPayload): Promise<AuthResponse> {
    const { data } = await api.post<AuthResponse>("/auth/login", payload);
    return data;
  },

  /**
   * Endpoint SIMAT bersifat publik. Memakai `publicApi` agar kegagalan login
   * tidak memicu logout/redirect global bila token lama masih tersimpan.
   */
  async getSimatConfig(): Promise<SimatConfigResponse> {
    const { data } = await publicApi.get<SimatConfigResponse>(
      "/auth/simat/config",
    );
    return data;
  },

  async loginSimat(payload: SimatLoginPayload): Promise<SimatLoginResponse> {
    const { data } = await publicApi.post<SimatLoginResponse>(
      "/auth/simat/login",
      payload,
    );
    return data;
  },

  async register(payload: RegisterPayload): Promise<RegisterResponse> {
    const { data } = await api.post<RegisterResponse>("/auth/register", payload);
    return data;
  },

  async me(): Promise<ProfileResponse> {
    const { data } = await api.get<ProfileResponse>("/auth/me");
    return data;
  },

  async uploadAvatar(file: File): Promise<AvatarResponse> {
    const formData = new FormData();
    formData.append("avatar", file);
    const { data } = await api.post<AvatarResponse>("/users/avatar", formData);
    return data;
  },

  async deleteAvatar(): Promise<AvatarResponse> {
    const { data } = await api.delete<AvatarResponse>("/users/avatar");
    return data;
  },
};
