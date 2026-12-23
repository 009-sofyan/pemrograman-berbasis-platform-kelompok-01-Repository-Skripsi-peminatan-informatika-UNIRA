import test, { after, before } from "node:test";
import assert from "node:assert/strict";
import http from "node:http";
import type { AddressInfo } from "node:net";

process.env.NODE_ENV = "test";
process.env.SIMAT_MODE = "http";
process.env.SIMAT_ALLOW_INSECURE_HTTP = "true";
process.env.SIMAT_CLIENT = "simat";
process.env.SIMAT_TIMEOUT_MS = "1500";

const NIM = "2099000001";
const PASSWORD = "MockPass#1";
const ACCESS = "test-access-token";

type HttpSimatClientCtor = new () => {
  requestToken(nim: string, password: string): Promise<{
    accessToken: string;
    refreshToken?: string;
  }>;
  fetchProfile(accessToken: string): Promise<{
    nim: string;
    nama: string;
    email: string;
    prodi: string;
    status: string;
    type: string;
  }>;
};

type SimatErrorCtor = new (...args: never[]) => Error & {
  kind: string;
  statusCode: number;
  publicMessage: string;
  diagnostic: string | null;
};

let server: http.Server;
let client: InstanceType<HttpSimatClientCtor>;
let SimatErrorClass: SimatErrorCtor;
let baseUrl: string;
let streamingFinished = false;
let streamingAborted = false;

function tokenBody(): unknown {
  return {
    data: {
      attributes: {
        access: ACCESS,
        refresh: "test-refresh-token",
      },
    },
  };
}

function profileBody(): unknown {
  return {
    data: {
      id: NIM,
      type: "pengguna",
      attributes: {
        type: "mhs",
        prodi: "INFORMATIKA-MOCK",
        nama: "Mahasiswa Fiktif Satu",
        email: "fiktif.satu@example.test",
        status: "aktif",
        thumbnail: "/foto/fiktif.jpg",
      },
    },
  };
}

before(async () => {
  const httpClientModule = await import(
    "../src/services/simat/httpClient.js"
  );
  const typesModule = await import("../src/services/simat/types.js");

  SimatErrorClass = typesModule.SimatError as unknown as SimatErrorCtor;

  server = http.createServer((req, res) => {
    const chunks: Buffer[] = [];

    req.on("data", (chunk: Buffer) => chunks.push(chunk));
    req.on("end", () => {
      const body = Buffer.concat(chunks).toString("utf8");

      if (req.method === "POST" && req.url === "/v1/token") {
        const params = new URLSearchParams(body);
        const username = params.get("username") ?? "";

        if (username === "timeout") {
          setTimeout(() => {
            res.writeHead(200, { "Content-Type": "application/json" });
            res.end(JSON.stringify(tokenBody()));
          }, 500);
          return;
        }

        if (username === "malformed") {
          res.writeHead(200, { "Content-Type": "application/json" });
          res.end("bukan json");
          return;
        }

        if (username === "tanpa-access") {
          res.writeHead(200, { "Content-Type": "application/json" });
          res.end(JSON.stringify({ data: { attributes: {} } }));
          return;
        }

        if (username === "oversized") {
          res.writeHead(200, { "Content-Type": "application/json" });
          res.end(
            JSON.stringify({
              data: { attributes: { access: "x".repeat(600 * 1024) } },
            })
          );
          return;
        }

        if (username === "forbidden") {
          res.writeHead(403, { "Content-Type": "application/json" });
          res.end(
            JSON.stringify({
              errors: [{ status: "403", title: "Forbidden", detail: "forbidden" }],
            })
          );
          return;
        }

        if (username === "redirect") {
          res.writeHead(302, { Location: "/v1/saya" });
          res.end();
          return;
        }

        if (username === "prefixed") {
          res.writeHead(200, { "Content-Type": "application/json" });
          res.end(
            JSON.stringify({
              data: { attributes: { access: `Bearer ${ACCESS}` } },
            })
          );
          return;
        }

        if (username === "unknown") {
          res.writeHead(422, { "Content-Type": "application/json" });
          res.end(
            JSON.stringify({
              errors: [{ status: "422", detail: "Tidak ada akun yang sesuai" }],
            })
          );
          return;
        }

        if (username === "slow-body") {
          res.writeHead(200, { "Content-Type": "application/json" });
          res.write('{"data":');
          setTimeout(() => {
            res.end('{"attributes":{"access":"lambat"}}}');
          }, 500);
          return;
        }

        if (username === "streaming-oversized") {
          res.writeHead(200, { "Content-Type": "application/json" });
          let chunks = 0;
          const timer = setInterval(() => {
            if (res.destroyed) {
              clearInterval(timer);
              return;
            }
            res.write(
              '{"data":{"attributes":{"access":"' +
                "x".repeat(64 * 1024) +
                '"}}'
            );
            chunks += 1;
            if (chunks >= 64) {
              clearInterval(timer);
              streamingFinished = true;
              res.end();
            }
          }, 5);
          res.on("close", () => {
            clearInterval(timer);
            if (!streamingFinished) streamingAborted = true;
          });
          return;
        }

        if (
          username === NIM &&
          params.get("password") === PASSWORD &&
          params.get("client") === "simat"
        ) {
          res.writeHead(200, { "Content-Type": "application/json" });
          res.end(JSON.stringify(tokenBody()));
          return;
        }

        res.writeHead(401, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ errors: [{ detail: "invalid" }] }));
        return;
      }

      if (req.method === "GET" && req.url === "/v1/saya") {
        const authorization = req.headers.authorization;

        if (authorization === `Bearer ${ACCESS}`) {
          res.writeHead(200, { "Content-Type": "application/json" });
          res.end(JSON.stringify(profileBody()));
          return;
        }

        if (authorization === "Bearer profil-tidak-lengkap") {
          res.writeHead(200, { "Content-Type": "application/json" });
          res.end(JSON.stringify({ data: { id: NIM } }));
          return;
        }

        if (authorization === "Bearer forbidden-profile") {
          res.writeHead(403, { "Content-Type": "application/json" });
          res.end(
            JSON.stringify({
              errors: [{ status: "403", title: "Forbidden", detail: "forbidden" }],
            })
          );
          return;
        }

        if (authorization === "Bearer oversized-error-profile") {
          res.writeHead(403, { "Content-Type": "application/json" });
          res.end(
            JSON.stringify({
              errors: [{ status: "403", title: "Forbidden" }],
            }) + " ".repeat(64 * 1024)
          );
          return;
        }

        if (authorization === "Bearer gateway-blocked") {
          res.writeHead(403, { "Content-Type": "text/html; charset=UTF-8" });
          res.end(
            "<!DOCTYPE html><html><head><title>403 Forbidden</title></head>" +
              "<body><h1>Forbidden</h1><p>Request blocked</p></body></html>"
          );
          return;
        }

        res.writeHead(401, { "Content-Type": "application/json" });
        res.end("{}");
        return;
      }

      res.writeHead(404, { "Content-Type": "application/json" });
      res.end("{}");
    });
  });

  await new Promise<void>((resolve) => {
    server.listen(0, "127.0.0.1", () => resolve());
  });

  const address = server.address() as AddressInfo;
  baseUrl = `http://127.0.0.1:${address.port}`;
  process.env.SIMAT_BASE_URL = baseUrl;

  client = new httpClientModule.HttpSimatClient();
});

after(async () => {
  server.closeAllConnections?.();
  await new Promise<void>((resolve) => {
    server.close(() => resolve());
  });
});

function asSimatError(error: unknown): InstanceType<SimatErrorCtor> {
  assert.ok(error instanceof SimatErrorClass);
  return error as InstanceType<SimatErrorCtor>;
}

test("klien HTTP mem-parsing token dan profil JSON:API", async () => {
  const tokens = await client.requestToken(NIM, PASSWORD);
  assert.equal(tokens.accessToken, ACCESS);
  assert.equal(tokens.refreshToken, "test-refresh-token");

  const profile = await client.fetchProfile(tokens.accessToken);
  assert.equal(profile.nim, NIM);
  assert.equal(profile.type, "mhs");
  assert.equal(profile.prodi, "INFORMATIKA-MOCK");
  assert.equal(profile.status, "aktif");
  assert.equal(profile.email, "fiktif.satu@example.test");
});

test("token yang sudah berawalan Bearer tidak dikirim ganda", async () => {
  const tokens = await client.requestToken("prefixed", PASSWORD);
  assert.equal(tokens.accessToken, ACCESS);

  // Bila normalisasi gagal, header menjadi `Bearer Bearer <token>` dan mock
  // server akan membalas 401.
  const profile = await client.fetchProfile(tokens.accessToken);
  assert.equal(profile.nim, NIM);
});

test("kredensial salah dipetakan ke 401 tanpa detail internal", async () => {
  await assert.rejects(
    () => client.requestToken(NIM, "PasswordSalah"),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "invalid_credentials");
      assert.equal(simatError.statusCode, 401);
      assert.doesNotMatch(simatError.publicMessage, /PasswordSalah/);
      return true;
    }
  );
});

test("422 dari token SIMAT dipetakan sebagai kredensial salah", async () => {
  await assert.rejects(
    () => client.requestToken("unknown", PASSWORD),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "invalid_credentials");
      assert.equal(simatError.statusCode, 401);
      assert.match(simatError.publicMessage, /NIM atau password/i);
      return true;
    }
  );
});

test("403 dari SIMAT tidak dilewati dan dipetakan sebagai forbidden", async () => {
  await assert.rejects(
    () => client.requestToken("forbidden", PASSWORD),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "forbidden");
      assert.equal(simatError.statusCode, 403);
      assert.match(simatError.publicMessage, /ditolak/i);
      return true;
    }
  );
});

test("403 dari profil SIMAT tidak dilewati dan dipetakan sebagai forbidden", async () => {
  await assert.rejects(
    () => client.fetchProfile("forbidden-profile"),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "forbidden");
      assert.equal(simatError.statusCode, 403);
      assert.match(simatError.publicMessage, /profil SIMAT ditolak/i);
      return true;
    }
  );
});

test("403 JSON dari aplikasi SIMAT ditandai origin=api tanpa mencatat body", async () => {
  const captured: string[] = [];
  const original = console.info;
  console.info = (...args: unknown[]) => {
    captured.push(args.map(String).join(" "));
  };

  try {
    await assert.rejects(
      () => client.fetchProfile("forbidden-profile"),
      (error: unknown) => {
        const simatError = asSimatError(error);
        assert.equal(simatError.kind, "forbidden");
        assert.equal(simatError.statusCode, 403);
        assert.match(String(simatError.diagnostic), /origin=api/);
        assert.match(String(simatError.diagnostic), /api_title=Forbidden/);
        return true;
      }
    );
  } finally {
    console.info = original;
  }

  const logs = captured.join("\n");
  assert.match(logs, /origin=api/);
  // `detail` dari body tidak boleh ikut tercatat.
  assert.doesNotMatch(logs, /detail=/);
});

test("403 HTML dari gateway/WAF dipetakan sebagai diblokir, bukan ditolak aplikasi", async () => {
  const captured: string[] = [];
  const original = console.info;
  console.info = (...args: unknown[]) => {
    captured.push(args.map(String).join(" "));
  };

  try {
    await assert.rejects(
      () => client.fetchProfile("gateway-blocked"),
      (error: unknown) => {
        const simatError = asSimatError(error);
        assert.equal(simatError.kind, "forbidden");
        assert.equal(simatError.statusCode, 403);
        assert.match(simatError.publicMessage, /diblokir/i);
        assert.match(String(simatError.diagnostic), /origin=gateway/);
        return true;
      }
    );
  } finally {
    console.info = original;
  }

  const logs = captured.join("\n");
  assert.match(logs, /origin=gateway/);
  // Isi halaman HTML tidak boleh bocor ke log.
  assert.doesNotMatch(logs, /<html|<title|Forbidden<\/title>/i);
});

test("redirect tidak diikuti dan dilaporkan sebagai masalah konfigurasi", async () => {
  await assert.rejects(
    () => client.requestToken("redirect", PASSWORD),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "config");
      assert.equal(simatError.statusCode, 503);
      assert.match(simatError.publicMessage, /mengarahkan/i);
      assert.match(String(simatError.diagnostic), /location=\/v1\/saya/);
      return true;
    }
  );
});

test("respons token bukan JSON ditolak sebagai malformed", async () => {
  await assert.rejects(
    () => client.requestToken("malformed", PASSWORD),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "malformed");
      assert.equal(simatError.statusCode, 502);
      return true;
    }
  );
});

test("respons token tanpa access ditolak sebagai malformed", async () => {
  await assert.rejects(
    () => client.requestToken("tanpa-access", PASSWORD),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "malformed");
      assert.equal(simatError.statusCode, 502);
      return true;
    }
  );
});

test("respons yang terlalu besar ditolak sebagai malformed", async () => {
  await assert.rejects(
    () => client.requestToken("oversized", PASSWORD),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "malformed");
      assert.equal(simatError.statusCode, 502);
      assert.match(simatError.publicMessage, /terlalu besar/i);
      return true;
    }
  );
});

test("respons streaming yang melebihi batas dibatalkan dan ditolak sebagai malformed", async () => {
  streamingFinished = false;
  streamingAborted = false;

  await assert.rejects(
    () => client.requestToken("streaming-oversized", PASSWORD),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "malformed");
      assert.equal(simatError.statusCode, 502);
      assert.match(simatError.publicMessage, /terlalu besar/i);
      return true;
    }
  );

  // Beri kesempatan event close sisi server diproses.
  await new Promise((resolve) => setTimeout(resolve, 50));
  assert.equal(streamingFinished, false);
  assert.equal(streamingAborted, true);
});

test("body error besar tetap diklasifikasi tanpa dihabiskan seluruhnya", async () => {
  await assert.rejects(
    () => client.fetchProfile("oversized-error-profile"),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "forbidden");
      assert.equal(simatError.statusCode, 403);
      assert.match(String(simatError.diagnostic), /origin=api/);
      assert.match(String(simatError.diagnostic), /api_title=Forbidden/);
      return true;
    }
  );
});

test("profil SIMAT tidak lengkap ditolak sebagai malformed", async () => {
  await assert.rejects(
    () => client.fetchProfile("profil-tidak-lengkap"),
    (error: unknown) => {
      const simatError = asSimatError(error);
      assert.equal(simatError.kind, "malformed");
      assert.equal(simatError.statusCode, 502);
      return true;
    }
  );
});

test("timeout dipetakan ke 503 tanpa menggantung", async () => {
  const previous = process.env.SIMAT_TIMEOUT_MS;
  process.env.SIMAT_TIMEOUT_MS = "100";

  try {
    await assert.rejects(
      () => client.requestToken("timeout", PASSWORD),
      (error: unknown) => {
        const simatError = asSimatError(error);
        assert.equal(simatError.kind, "unavailable");
        assert.equal(simatError.statusCode, 503);
        return true;
      }
    );
  } finally {
    process.env.SIMAT_TIMEOUT_MS = previous;
  }
});

test("timeout juga berlaku saat membaca body respons", async () => {
  const previous = process.env.SIMAT_TIMEOUT_MS;
  process.env.SIMAT_TIMEOUT_MS = "100";

  try {
    await assert.rejects(
      () => client.requestToken("slow-body", PASSWORD),
      (error: unknown) => {
        const simatError = asSimatError(error);
        assert.equal(simatError.kind, "unavailable");
        assert.equal(simatError.statusCode, 503);
        return true;
      }
    );
  } finally {
    process.env.SIMAT_TIMEOUT_MS = previous;
  }
});

test("HTTP tanpa TLS ditolak kecuali diizinkan eksplisit", async () => {
  const previousAllow = process.env.SIMAT_ALLOW_INSECURE_HTTP;
  process.env.SIMAT_ALLOW_INSECURE_HTTP = "false";

  try {
    await assert.rejects(
      () => client.requestToken(NIM, PASSWORD),
      (error: unknown) => {
        const simatError = asSimatError(error);
        assert.equal(simatError.kind, "config");
        assert.equal(simatError.statusCode, 503);
        assert.match(simatError.publicMessage, /HTTPS/i);
        return true;
      }
    );
  } finally {
    process.env.SIMAT_ALLOW_INSECURE_HTTP = previousAllow;
  }
});

test("password dan token tidak dicatat ke log", async () => {
  const captured: string[] = [];
  const original = {
    log: console.log,
    warn: console.warn,
    error: console.error,
    info: console.info,
  };

  console.log = (...args: unknown[]) => {
    captured.push(args.map(String).join(" "));
  };
  console.warn = (...args: unknown[]) => {
    captured.push(args.map(String).join(" "));
  };
  console.error = (...args: unknown[]) => {
    captured.push(args.map(String).join(" "));
  };
  // `logSimat` memakai console.info; ikut ditangkap agar regresi kebocoran
  // token/password pada jalur log SIMAT benar-benar terdeteksi.
  console.info = (...args: unknown[]) => {
    captured.push(args.map(String).join(" "));
  };

  try {
    const tokens = await client.requestToken(NIM, PASSWORD);
    await client.fetchProfile(tokens.accessToken);
  } finally {
    console.log = original.log;
    console.warn = original.warn;
    console.error = original.error;
    console.info = original.info;
  }

  const logs = captured.join("\n");
  assert.doesNotMatch(logs, new RegExp(PASSWORD.replace(/[#]/g, "\\$&")));
  assert.doesNotMatch(logs, new RegExp(ACCESS));
});
