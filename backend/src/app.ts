import cors from "cors";
import express from "express";
import { sql } from "drizzle-orm";
import { db } from "./db/index.js";
import { getTrustProxy } from "./config/env.js";
import authRoutes from "./routes/authRoutes.js";
import simatRoutes from "./routes/simatRoutes.js";
import skripsiRoutes from "./routes/skripsiRoutes.js";
import mahasiswaRoutes from "./routes/mahasiswaRoutes.js";
import persetujuanRoutes from "./routes/persetujuanRoutes.js";
import peminatanRoutes from "./routes/peminatanRoutes.js";
import dashboardRoutes from "./routes/dashboardRoutes.js";
import pemetaanRoutes from "./routes/pemetaanRoutes.js";
import tendikRoutes from "./routes/tendikRoutes.js";
import userRoutes from "./routes/userRoutes.js";
import { errorHandler, notFoundHandler } from "./middlewares/errorHandler.js";
import { apiRateLimiter } from "./middlewares/rateLimit.js";
import {
  AVATAR_UPLOAD_DIR,
  COVER_UPLOAD_DIR,
} from "./utils/uploads.js";

const app = express();

app.use(cors({
  origin: [
    "http://localhost:5000",
    "http://127.0.0.1:5000",
    "http://localhost:3000",
    "http://localhost:5173",
    "http://127.0.0.1:5173"
  ],
  methods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
  allowedHeaders: ["Content-Type", "Authorization"]
}));

app.disable("x-powered-by");
app.set("trust proxy", getTrustProxy());

app.get("/", (_req, res) => {
  res.json({
    message: "API Repository Skripsi FT UNIRA berhasil berjalan!",
  });
});

// Batas body JSON menjaga request biasa tetap ringan. Upload PDF ditangani
// Multer dengan batas tersendiri (10 MB).
app.use(express.json({ limit: "1mb" }));
app.use(express.urlencoded({ extended: true, limit: "1mb" }));

app.get("/health", async (_req, res) => {
  try {
    await db.execute(sql`SELECT 1`);
    return res.json({ status: "ok" });
  } catch (error) {
    console.error("Health check database gagal:", error);
    return res.status(500).json({ status: "error" });
  }
});

// Cover skripsi bersifat publik. Nama file UUID membuat cache jangka panjang
// aman karena isi URL yang sama tidak pernah berubah.
app.use(
    "/uploads/covers",
    express.static(COVER_UPLOAD_DIR, {
        dotfiles: "deny",
        index: false,
        redirect: false,
        maxAge: "7d",
        immutable: true,
        setHeaders: (res) => {
            res.setHeader(
                "Cache-Control",
                "public, max-age=604800, immutable"
            );
            res.setHeader("X-Content-Type-Options", "nosniff");
        },
    })
);

// Avatar publik memakai nama file UUID sehingga cache panjang aman.
app.use(
    "/uploads/avatars",
    express.static(AVATAR_UPLOAD_DIR, {
        dotfiles: "deny",
        index: false,
        redirect: false,
        maxAge: "7d",
        immutable: true,
        setHeaders: (res) => {
            res.setHeader(
                "Cache-Control",
                "public, max-age=604800, immutable"
            );
            res.setHeader("X-Content-Type-Options", "nosniff");
        },
    })
);

app.use("/api", apiRateLimiter);

app.use("/api/auth/simat", simatRoutes);
app.use("/api/auth", authRoutes);
app.use("/api/users", userRoutes);
app.use("/api/skripsi", skripsiRoutes);
app.use("/api/mahasiswa", mahasiswaRoutes);
app.use("/api/persetujuan", persetujuanRoutes);
app.use("/api/peminatan", peminatanRoutes);
app.use("/api/dashboard", dashboardRoutes);
app.use("/api/pemetaan", pemetaanRoutes);
app.use("/api/tendik", tendikRoutes);

app.use(notFoundHandler);
app.use(errorHandler);

export default app;