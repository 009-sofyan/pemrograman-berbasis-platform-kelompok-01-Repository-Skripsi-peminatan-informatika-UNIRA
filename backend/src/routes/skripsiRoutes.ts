import { Router } from "express";
import {
    createSkripsi,
    getSkripsi,
    getSkripsiById,
    getMySkripsi,
    getPublicSkripsi,
    getPublicSkripsiById,
    updateSkripsi,
    deleteSkripsi,
    reviseSkripsi,
    submitSkripsi,
    downloadSkripsi,
    downloadSkripsiFile,
} from "../controllers/skripsiControllers.js";
import { uploadSkripsi } from "../middlewares/uploadSkripsi.js";
import { uploadFileSkripsi } from "../controllers/skripsiControllers.js";
import {
    deleteCoverSkripsi,
    uploadCoverSkripsi,
} from "../controllers/skripsiCoverControllers.js";
import { authMiddleware } from "../middlewares/authMiddleware.js";
import { allowRoles } from "../middlewares/roleMiddleware.js";
import { precheckSkripsiUpload } from "../middlewares/precheckSkripsiUpload.js";
import { precheckSkripsiCover } from "../middlewares/precheckSkripsiCover.js";
import { uploadSkripsiCover } from "../middlewares/uploadCover.js";
import {
    downloadRateLimiter,
    uploadRateLimiter,
} from "../middlewares/rateLimit.js";
import {
    validateBody,
    validateParams,
    validateQuery,
} from "../validation/validate.js";
import {
    createSkripsiSchema,
    emptyBodySchema,
    idParamSchema,
    skripsiListQuerySchema,
    updateSkripsiSchema,
} from "../validation/schemas.js";

const router = Router();

// Katalog publik: hanya skripsi dengan status "disetujui".
router.get("/public", validateQuery(skripsiListQuerySchema), getPublicSkripsi);
router.get(
    "/public/:id",
    validateParams(idParamSchema),
    getPublicSkripsiById
);

// Harus dideklarasikan sebelum "/:id" agar tidak dianggap ID.
router.get(
    "/saya",
    authMiddleware,
    allowRoles("mahasiswa"),
    getMySkripsi
);

router.post(
    "/",
    authMiddleware,
    allowRoles("mahasiswa"),
    validateBody(createSkripsiSchema),
    createSkripsi
);
router.post(
    "/:id/upload",
    authMiddleware,
    allowRoles("mahasiswa"),
    validateParams(idParamSchema),
    uploadRateLimiter,
    precheckSkripsiUpload,
    uploadSkripsi,
    uploadFileSkripsi
);
router.post(
    "/:id/cover",
    authMiddleware,
    allowRoles("mahasiswa", "kaprodi", "tendik"),
    validateParams(idParamSchema),
    uploadRateLimiter,
    precheckSkripsiCover,
    uploadSkripsiCover,
    uploadCoverSkripsi
);
router.delete(
    "/:id/cover",
    authMiddleware,
    allowRoles("mahasiswa", "kaprodi", "tendik"),
    validateParams(idParamSchema),
    precheckSkripsiCover,
    deleteCoverSkripsi
);
router.get(
    "/",
    authMiddleware,
    allowRoles("mahasiswa", "kaprodi", "tendik"),
    validateQuery(skripsiListQuerySchema),
    getSkripsi
);
// Unduhan publik (tanpa token) hanya untuk skripsi disetujui. Route internal
// /:id/file tetap memakai autentikasi untuk draft/pengajuan.
router.get(
    "/:id/download",
    validateParams(idParamSchema),
    downloadRateLimiter,
    downloadSkripsi
);
router.get(
    "/:id/file",
    authMiddleware,
    allowRoles("mahasiswa", "kaprodi", "tendik"),
    validateParams(idParamSchema),
    downloadSkripsiFile
);
router.get(
    "/:id",
    authMiddleware,
    allowRoles("mahasiswa", "kaprodi", "tendik"),
    validateParams(idParamSchema),
    getSkripsiById
);
router.put(
    "/:id",
    authMiddleware,
    allowRoles("mahasiswa"),
    validateParams(idParamSchema),
    validateBody(updateSkripsiSchema),
    updateSkripsi
);
router.patch(
    "/:id/revisi",
    authMiddleware,
    allowRoles("mahasiswa"),
    validateParams(idParamSchema),
    validateBody(updateSkripsiSchema),
    reviseSkripsi
);
router.delete(
    "/:id",
    authMiddleware,
    allowRoles("mahasiswa"),
    validateParams(idParamSchema),
    deleteSkripsi
);
router.patch(
    "/:id/submit",
    authMiddleware,
    allowRoles("mahasiswa"),
    validateParams(idParamSchema),
    validateBody(emptyBodySchema),
    submitSkripsi
);

export default router;
