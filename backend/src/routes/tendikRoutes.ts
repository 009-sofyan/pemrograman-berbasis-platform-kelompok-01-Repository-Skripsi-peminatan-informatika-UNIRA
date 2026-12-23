import { Router } from "express";

import {
    approveRegistration,
    getRegistrations,
    rejectRegistration,
} from "../controllers/tendikRegistrationControllers.js";
import {
    approveSimatLinkRequest,
    getSimatLinkRequests,
    rejectSimatLinkRequest,
} from "../controllers/tendikSimatLinkControllers.js";
import { getVerificationQueue } from "../controllers/tendikVerificationQueueControllers.js";
import { authMiddleware } from "../middlewares/authMiddleware.js";
import { allowRoles } from "../middlewares/roleMiddleware.js";
import {
    validateBody,
    validateParams,
    validateQuery,
} from "../validation/validate.js";
import {
    approveRegistrationSchema,
    emptyBodySchema,
    idParamSchema,
    rejectRegistrationSchema,
    tendikRegistrationQuerySchema,
    tendikSimatLinkQuerySchema,
    tendikVerificationQueueQuerySchema,
} from "../validation/schemas.js";

const router = Router();

router.use(authMiddleware, allowRoles("tendik"));

router.get(
    "/antrean-verifikasi",
    validateQuery(tendikVerificationQueueQuerySchema),
    getVerificationQueue
);

router.get(
    "/registrasi",
    validateQuery(tendikRegistrationQuerySchema),
    getRegistrations
);

router.post(
    "/registrasi/:id/setujui",
    validateParams(idParamSchema),
    validateBody(approveRegistrationSchema),
    approveRegistration
);

router.post(
    "/registrasi/:id/tolak",
    validateParams(idParamSchema),
    validateBody(rejectRegistrationSchema),
    rejectRegistration
);

router.get(
    "/tautan-simat",
    validateQuery(tendikSimatLinkQuerySchema),
    getSimatLinkRequests
);

router.post(
    "/tautan-simat/:id/setujui",
    validateParams(idParamSchema),
    validateBody(emptyBodySchema),
    approveSimatLinkRequest
);

router.post(
    "/tautan-simat/:id/tolak",
    validateParams(idParamSchema),
    validateBody(rejectRegistrationSchema),
    rejectSimatLinkRequest
);

export default router;
