import test from "node:test";
import assert from "node:assert/strict";

import {
  validateSimatConfig,
  type SimatConfig,
} from "../src/config/simat.js";
import {
  DEFAULT_MOCK_ACCOUNTS,
  MOCK_INFORMATIKA_PRODI,
  MockSimatClient,
} from "../src/services/simat/mockClient.js";
import {
  SimatError,
  type SimatProfile,
} from "../src/services/simat/types.js";
import { validateSimatProfile } from "../src/services/simat/validation.js";

function baseConfig(overrides: Partial<SimatConfig> = {}): SimatConfig {
  return {
    enabled: true,
    mode: "mock",
    baseUrl: "",
    clientId: "simat",
    profilePath: "/v1/saya",
    timeoutMs: 1000,
    prodiInformatika: [MOCK_INFORMATIKA_PRODI],
    prodiNama: "Informatika",
    allowedStatuses: ["aktif"],
    expectedType: "mhs",
    allowInsecureHttp: false,
    photoEnabled: false,
    photoBaseUrl: "",
    ...overrides,
  };
}

function profil(overrides: Partial<SimatProfile> = {}): SimatProfile {
  return {
    nim: "2099000001",
    nama: "Mahasiswa Fiktif Satu",
    email: "fiktif.satu@example.test",
    prodi: MOCK_INFORMATIKA_PRODI,
    status: "aktif",
    type: "mhs",
    ...overrides,
  };
}

function expectSimatError(
  action: () => void,
  statusCode: number,
  messagePattern?: RegExp
): void {
  let thrown: unknown = null;

  try {
    action();
  } catch (error) {
    thrown = error;
  }

  assert.ok(thrown instanceof SimatError, "harus melempar SimatError");
  assert.equal((thrown as SimatError).statusCode, statusCode);

  if (messagePattern) {
    assert.match((thrown as SimatError).publicMessage, messagePattern);
  }
}

test("profil SIMAT valid untuk Informatika diterima", () => {
  assert.doesNotThrow(() =>
    validateSimatProfile(profil(), "2099000001", baseConfig())
  );
});

test("profil SIMAT dengan tipe bukan mahasiswa ditolak", () => {
  expectSimatError(
    () =>
      validateSimatProfile(
        profil({ type: "dosen" }),
        "2099000001",
        baseConfig()
      ),
    403,
    /bukan akun mahasiswa/i
  );
});

test("profil SIMAT dengan NIM tidak cocok ditolak", () => {
  expectSimatError(
    () => validateSimatProfile(profil(), "2099000009", baseConfig()),
    502,
    /Identitas pengguna tidak dapat diverifikasi melalui UNIRA\./
  );
});

test("profil SIMAT dengan prodi non-Informatika ditolak", () => {
  expectSimatError(
    () =>
      validateSimatProfile(
        profil({ prodi: "SISTEM-INFORMASI-MOCK" }),
        "2099000001",
        baseConfig()
      ),
    403,
    /Informatika/i
  );
});

test("profil SIMAT dengan status akademik tidak diizinkan ditolak", () => {
  expectSimatError(
    () =>
      validateSimatProfile(
        profil({ status: "nonaktif" }),
        "2099000001",
        baseConfig()
      ),
    403,
    /status akademik/i
  );
});

test("daftar status akademik kosong menolak login (fail-closed)", () => {
  expectSimatError(
    () =>
      validateSimatProfile(
        profil(),
        "2099000001",
        baseConfig({ allowedStatuses: [] })
      ),
    503,
    /belum dikonfigurasi/i
  );
});

test("kode prodi yang belum dikonfigurasi menolak semua login", () => {
  expectSimatError(
    () =>
      validateSimatProfile(profil(), "2099000001", baseConfig({
        prodiInformatika: [],
      })),
    503,
    /belum dikonfigurasi/i
  );
});

test("nama profil yang melebihi batas kolom ditolak", () => {
  expectSimatError(
    () =>
      validateSimatProfile(
        profil({ nama: "A".repeat(101) }),
        "2099000001",
        baseConfig()
      ),
    502,
    /Identitas pengguna tidak dapat diverifikasi melalui UNIRA\./
  );
});

test("email profil yang melebihi batas kolom ditolak", () => {
  expectSimatError(
    () =>
      validateSimatProfile(
        profil({
          email: `${"a".repeat(95)}@example.test`,
        }),
        "2099000001",
        baseConfig()
      ),
    502,
    /Identitas pengguna tidak dapat diverifikasi melalui UNIRA\./
  );
});

test("konfigurasi SIMAT menolak nilai mode yang tidak dikenal", () => {
  const previous = process.env.SIMAT_MODE;
  process.env.SIMAT_MODE = "mockk";

  try {
    assert.throws(() => validateSimatConfig(), /SIMAT_MODE/);
  } finally {
    process.env.SIMAT_MODE = previous;
  }
});

test("mode http wajib memiliki alamat API", () => {
  const previous = {
    enabled: process.env.SIMAT_ENABLED,
    mode: process.env.SIMAT_MODE,
    baseUrl: process.env.SIMAT_BASE_URL,
  };

  process.env.SIMAT_ENABLED = "true";
  process.env.SIMAT_MODE = "http";
  process.env.SIMAT_BASE_URL = "";

  try {
    assert.throws(() => validateSimatConfig(), /SIMAT_BASE_URL/);
  } finally {
    process.env.SIMAT_ENABLED = previous.enabled;
    process.env.SIMAT_MODE = previous.mode;
    process.env.SIMAT_BASE_URL = previous.baseUrl;
  }
});

test("mock client menolak password salah tanpa membocorkan detail", async () => {
  const client = new MockSimatClient();

  await assert.rejects(
    () => client.requestToken("2099000001", "PasswordSalah"),
    (error: unknown) => {
      assert.ok(error instanceof SimatError);
      assert.equal(error.kind, "invalid_credentials");
      assert.equal(error.statusCode, 401);
      assert.doesNotMatch(error.publicMessage, /PasswordSalah/);
      return true;
    }
  );
});

test("mock client mengembalikan profil fiktif yang valid", async () => {
  const client = new MockSimatClient();
  const tokens = await client.requestToken("2099000001", "MockPass#1");
  const result = await client.fetchProfile(tokens.accessToken);

  assert.equal(result.nim, "2099000001");
  assert.equal(result.prodi, MOCK_INFORMATIKA_PRODI);
  assert.equal(result.type, "mhs");
  assert.equal(result.email, "fiktif.satu@example.test");
  assert.ok(result.nama.length > 0);
});

test("data mock selalu fiktif dan memakai domain contoh", () => {
  assert.ok(DEFAULT_MOCK_ACCOUNTS.length >= 4);

  for (const akun of DEFAULT_MOCK_ACCOUNTS) {
    assert.match(akun.email, /@example\.test$/);
    assert.match(akun.nim, /^\d{10}$/);
  }
});
