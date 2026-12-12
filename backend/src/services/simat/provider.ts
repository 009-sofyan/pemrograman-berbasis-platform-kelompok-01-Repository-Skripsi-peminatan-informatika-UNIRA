import { getSimatConfig } from "../../config/simat.js";
import { HttpSimatClient } from "./httpClient.js";
import { MockSimatClient } from "./mockClient.js";
import type { SimatClient } from "./types.js";

let overrideClient: SimatClient | null = null;

/**
 * Mengganti klien SIMAT saat pengujian. Gunakan `null` untuk mengembalikan
 * perilaku berdasarkan konfigurasi environment.
 */
export function setSimatClientForTesting(client: SimatClient | null): void {
  overrideClient = client;
}

export function getSimatClient(): SimatClient {
  if (overrideClient) return overrideClient;

  return getSimatConfig().mode === "http"
    ? new HttpSimatClient()
    : new MockSimatClient();
}
