import { Router } from "express";
import { authMiddleware } from "../middlewares/authMiddleware.js";
import { uploadRateLimiter } from "../middlewares/rateLimit.js";
import { uploadUserAvatar } from "../middlewares/uploadAvatar.js";
import {
    deleteAvatar,
    uploadAvatar,
} from "../controllers/userControllers.js";

const router = Router();

router.post(
    "/avatar",
    authMiddleware,
    uploadRateLimiter,
    uploadUserAvatar,
    uploadAvatar
);
router.delete("/avatar", authMiddleware, deleteAvatar);

export default router;
