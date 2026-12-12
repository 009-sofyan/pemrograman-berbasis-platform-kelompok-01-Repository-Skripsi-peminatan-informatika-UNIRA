import { Router } from "express";

import {
  simatConfig,
  simatLogin,
  simatPhoto,
} from "../controllers/simatAuthControllers.js";
import { simatLoginRateLimiter } from "../middlewares/rateLimit.js";
import { validateBody } from "../validation/validate.js";
import { simatLoginSchema } from "../validation/schemas.js";

const router = Router();

router.get("/config", simatConfig);
// Akses foto memakai tiket bertanda tangan pada query, bukan Bearer, karena
// dimuat langsung oleh tag <img>. Tiket diverifikasi di controller.
router.get("/photo", simatPhoto);
router.post(
  "/login",
  simatLoginRateLimiter,
  validateBody(simatLoginSchema),
  simatLogin
);

export default router;
