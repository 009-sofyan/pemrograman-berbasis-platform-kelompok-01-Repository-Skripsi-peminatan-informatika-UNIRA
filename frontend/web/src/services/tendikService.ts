import { api } from "../lib/api";
import type {
  ApproveRegistrationPayload,
  ApproveSimatLinkResponse,
  RegistrationListParams,
  RegistrationListResponse,
  RejectRegistrationPayload,
  SimpleMessageResponse,
  SimatLinkListParams,
  SimatLinkListResponse,
  VerificationQueueParams,
  VerificationQueueResponse,
} from "../types";

export const tendikService = {
  async listVerificationQueue(
    params: VerificationQueueParams = {},
  ): Promise<VerificationQueueResponse> {
    const { data } = await api.get<VerificationQueueResponse>(
      "/tendik/antrean-verifikasi",
      {
        params: {
          ...(params.kategori ? { kategori: params.kategori } : {}),
          ...(params.status ? { status: params.status } : {}),
          ...(params.q ? { q: params.q } : {}),
          ...(params.page ? { page: params.page } : {}),
          ...(params.limit ? { limit: params.limit } : {}),
        },
      },
    );
    return data;
  },

  async listRegistrations(
    params: RegistrationListParams = {},
  ): Promise<RegistrationListResponse> {
    const { data } = await api.get<RegistrationListResponse>(
      "/tendik/registrasi",
      {
        params: {
          ...(params.status ? { status: params.status } : {}),
          ...(params.q ? { q: params.q } : {}),
          ...(params.page ? { page: params.page } : {}),
          ...(params.limit ? { limit: params.limit } : {}),
        },
      },
    );
    return data;
  },

  async approveRegistration(
    id: number,
    payload: ApproveRegistrationPayload,
  ): Promise<SimpleMessageResponse> {
    const { data } = await api.post<SimpleMessageResponse>(
      `/tendik/registrasi/${id}/setujui`,
      payload,
    );
    return data;
  },

  async rejectRegistration(
    id: number,
    payload: RejectRegistrationPayload,
  ): Promise<SimpleMessageResponse> {
    const { data } = await api.post<SimpleMessageResponse>(
      `/tendik/registrasi/${id}/tolak`,
      payload,
    );
    return data;
  },

  async listSimatLinks(
    params: SimatLinkListParams = {},
  ): Promise<SimatLinkListResponse> {
    const { data } = await api.get<SimatLinkListResponse>(
      "/tendik/tautan-simat",
      {
        params: {
          ...(params.status ? { status: params.status } : {}),
          ...(params.q ? { q: params.q } : {}),
          ...(params.page ? { page: params.page } : {}),
          ...(params.limit ? { limit: params.limit } : {}),
        },
      },
    );
    return data;
  },

  async approveSimatLink(id: number): Promise<ApproveSimatLinkResponse> {
    const { data } = await api.post<ApproveSimatLinkResponse>(
      `/tendik/tautan-simat/${id}/setujui`,
      {},
    );
    return data;
  },

  async rejectSimatLink(
    id: number,
    payload: RejectRegistrationPayload,
  ): Promise<SimpleMessageResponse> {
    const { data } = await api.post<SimpleMessageResponse>(
      `/tendik/tautan-simat/${id}/tolak`,
      payload,
    );
    return data;
  },
};
