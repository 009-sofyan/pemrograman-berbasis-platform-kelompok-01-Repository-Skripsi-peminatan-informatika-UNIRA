import test, { after, before, beforeEach } from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import http from "node:http";
import type { AddressInfo } from "node:net";

import {
  SIMAT_PHOTO_MAX_BYTES,
  clearSimatPhotoCacheForTesting,
  detectImageMimeType,
  fetchSimatPhoto,
  resolveSimatPhotoTarget,
} from "../src/services/simat/photoProxy.js";
import {
  signSimatPhotoTicket,
  verifySimatPhotoTicket,
} from "../src/services/simat/photoTicket.js";

process.env.NODE_ENV = "test";
process.env.JWT_SECRET = crypto.randomBytes(32).toString("hex");
process.env.SIMAT_ENABLED = "false";
process.env.SIMAT_MODE = "http";
process.env.SIMAT_PHOTO_ENABLED = "true";
process.env.SIMAT_ALLOW_INSECURE_HTTP = "true";
process.env.SIMAT_TIMEOUT_MS = "1000";

const JPEG = Buffer.concat([
  Buffer.from([0xff, 0xd8, 0xff, 0xe0]),
  Buffer.alloc(64, 0x00),
]);
const PNG = Buffer.concat([
  Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
  Buffer.alloc(64, 0x00),
]);
const OVERSIZED = Buffer.concat([
  Buffer.from([0xff, 0xd8, 0xff, 0xe0]),
  Buffer.alloc(SIMAT_PHOTO_MAX_BYTES + 1, 0x00),
]);

let server: http.Server;
let baseUrl: string;
let hits = 0;

before(async () => {
  server = http.createServer((req, res) => {
    hits += 1;

    if (req.url === "/valid.jpg") {
      res.writeHead(200, { "Content-Type": "image/jpeg" });
      res.end(JPEG);
      return;
    }

    if (req.url === "/valid.png") {
      res.writeHead(200, { "Content-Type": "image/png" });
      res.end(PNG);
      return;
    }

    if (req.url === "/mismatch.jpg") {
      // Content-Type mengaku PNG, isi sebenarnya JPEG.
      res.writeHead(200, { "Content-Type": "image/png" });
      res.end(JPEG);
      return;
    }

    if (req.url === "/teks.jpg") {
      res.writeHead(200, { "Content-Type": "text/plain" });
      res.end("bukan gambar");
      return;
    }

    if (req.url === "/besar.jpg") {
      res.writeHead(200, { "Content-Type": "image/jpeg" });
      res.end(OVERSIZED);
      return;
    }

    res.writeHead(404, { "Content-Type": "text/plain" });
    res.end("tidak ada");
  });

  await new Promise<void>((resolve) => {
    server.listen(0, "127.0.0.1", () => resolve());
  });

  const address = server.address() as AddressInfo;
  baseUrl = `http://127.0.0.1:${address.port}`;
  process.env.SIMAT_PHOTO_BASE_URL = baseUrl;
});

after(async () => {
  server.closeAllConnections?.();
  await new Promise<void>((resolve) => {
    server.close(() => resolve());
  });
});

beforeEach(() => {
  clearSimatPhotoCacheForTesting();
  hits = 0;
});

test("foto JPEG valid diterima dan di-cache maksimal satu jam", async () => {
  const first = await fetchSimatPhoto("/valid.jpg");

  assert.ok(first);
  assert.equal(first.contentType, "image/jpeg");
  assert.equal(first.body.equals(JPEG), true);

  const second = await fetchSimatPhoto("/valid.jpg");

  assert.ok(second);
  assert.equal(hits, 1, "permintaan kedua harus memakai cache internal");
});

test("foto PNG valid diterima", async () => {
  const photo = await fetchSimatPhoto("/valid.png");

  assert.ok(photo);
  assert.equal(photo.contentType, "image/png");
});

test("Content-Type yang tidak cocok dengan magic bytes ditolak", async () => {
  assert.equal(await fetchSimatPhoto("/mismatch.jpg"), null);
});

test("Content-Type non-gambar ditolak", async () => {
  assert.equal(await fetchSimatPhoto("/teks.jpg"), null);
});

test("foto melebihi 512 KB ditolak", async () => {
  assert.equal(await fetchSimatPhoto("/besar.jpg"), null);
});

test("URL absolut dan host lain tidak pernah menjadi target proxy", async () => {
  assert.equal(await fetchSimatPhoto("https://evil.example/foto.jpg"), null);
  assert.equal(await fetchSimatPhoto("//evil.example/foto.jpg"), null);
  assert.equal(await fetchSimatPhoto("../rahasia.jpg"), null);
  assert.equal(
    resolveSimatPhotoTarget("https://evil.example/foto.jpg"),
    null
  );
});

test("foto SIMAT nonaktif menolak semua permintaan", async () => {
  const previous = process.env.SIMAT_PHOTO_ENABLED;
  process.env.SIMAT_PHOTO_ENABLED = "false";

  try {
    const photo = await fetchSimatPhoto("/valid.jpg");
    assert.equal(photo, null);
    assert.equal(hits, 0);
  } finally {
    process.env.SIMAT_PHOTO_ENABLED = previous;
  }
});

test("deteksi magic bytes mengenali format gambar yang diizinkan", () => {
  assert.equal(detectImageMimeType(JPEG), "image/jpeg");
  assert.equal(detectImageMimeType(PNG), "image/png");
  assert.equal(
    detectImageMimeType(Buffer.from("GIF89a-bukan-gambar")),
    "image/gif"
  );
  assert.equal(
    detectImageMimeType(
      Buffer.concat([
        Buffer.from("RIFF"),
        Buffer.alloc(4, 0),
        Buffer.from("WEBP"),
      ])
    ),
    "image/webp"
  );
  assert.equal(detectImageMimeType(Buffer.from("bukan gambar")), null);
});

test("tiket foto terikat pengguna dan menolak tiket rusak", () => {
  const ticket = signSimatPhotoTicket(42, "/foto/mahasiswa.jpg");
  const payload = verifySimatPhotoTicket(ticket);

  assert.ok(payload);
  assert.equal(payload.uid, 42);
  assert.equal(payload.thumb, "/foto/mahasiswa.jpg");

  assert.equal(verifySimatPhotoTicket("bukan-tiket"), null);
  assert.equal(verifySimatPhotoTicket(`${ticket}x`), null);
  assert.equal(verifySimatPhotoTicket(""), null);
});
