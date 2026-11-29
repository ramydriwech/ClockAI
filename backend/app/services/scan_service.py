from datetime import datetime, timezone
from uuid import uuid4

from fastapi import BackgroundTasks, HTTPException, UploadFile, status
from motor.motor_asyncio import AsyncIOMotorDatabase

from app.core.config import Settings, get_settings
from app.models.constants import get_clinical_band, get_clinical_meaning
from app.schemas.scan import (
    CorrectionRequest,
    CorrectionResponse,
    FeedbackRequest,
    FeedbackResponse,
    HistoryItem,
    ScanDetailResponse,
    UploadScanResponse,
)
from app.services.model_service import MobileNetCDTService
from app.services.retraining_service import RetrainingService
from app.services.shap_service import ShapService
from app.services.storage_service import StorageService
from app.utils.drawing_normalizer import normalize_drawing_bytes
from app.utils.image_utils import compress_scan_image


class ScanService:
    def __init__(
        self,
        db: AsyncIOMotorDatabase,
        model_service: MobileNetCDTService,
        shap_service: ShapService,
        storage_service: StorageService,
        settings: Settings | None = None,
    ) -> None:
        self.db = db
        self.model_service = model_service
        self.shap_service = shap_service
        self.storage_service = storage_service
        self.settings = settings or get_settings()

    async def upload_scan(
        self,
        user_id: str,
        user_role: str,
        image_file: UploadFile,
    ) -> UploadScanResponse:
        if not image_file.content_type or not image_file.content_type.startswith("image/"):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Only image uploads are accepted",
            )

        raw_bytes = await image_file.read()
        if not raw_bytes:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Uploaded image is empty",
            )

        try:
            compressed_bytes = compress_scan_image(
                raw_bytes,
                max_side=self.settings.max_upload_image_side,
                quality=self.settings.upload_jpeg_quality,
            )
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=str(exc),
            ) from exc

        # Phone photos -> scan-like images (no-op for images that already look scanned).
        photo_normalized = False
        if self.settings.normalize_photo_uploads:
            compressed_bytes, photo_normalized = normalize_drawing_bytes(
                compressed_bytes,
                quality=self.settings.upload_jpeg_quality,
            )

        scan_id = uuid4().hex
        created_at = datetime.now(timezone.utc)

        image_key = f"scans/{user_id}/{scan_id}.jpg"
        image_url = await self.storage_service.upload_image(
            compressed_bytes,
            image_key,
            content_type="image/jpeg",
        )

        prediction = self.model_service.predict(compressed_bytes)
        shap_result = self.shap_service.explain(
            compressed_bytes,
            prediction.predicted_class,
        )

        shap_image_url = None
        shap_image_key = None
        if shap_result.overlay_bytes is not None:
            shap_image_key = f"shap/{user_id}/{scan_id}.png"
            shap_image_url = await self.storage_service.upload_image(
                shap_result.overlay_bytes,
                shap_image_key,
                content_type="image/png",
            )

        scan_doc = {
            "scan_id": scan_id,
            "image_url": image_url,
            "image_key": image_key,
            "owner_id": user_id,
            "owner_role": user_role,
            "model_predicted_class": prediction.predicted_class,
            "model_confidence": prediction.confidence,
            "model_probabilities": prediction.probabilities,
            "shap_interpretation": shap_result.interpretation,
            "shap_image_url": shap_image_url,
            "shap_image_key": shap_image_key,
            "clinical_meaning": get_clinical_meaning(prediction.predicted_class),
            "clinical_band": get_clinical_band(prediction.predicted_class),
            "status": "approved",
            "doctor_reviewed": False,
            "photo_normalized": photo_normalized,
            "created_at": created_at,
        }

        private_doc = dict(scan_doc)
        private_doc["source"] = "private"
        main_doc = dict(scan_doc)
        main_doc["source"] = "main"

        await self.db.private_scans.insert_one(private_doc)
        await self.db.main_scans.insert_one(main_doc)

        return UploadScanResponse(**private_doc)

    async def submit_feedback(
        self,
        scan_id: str,
        reviewer: dict,
        payload: FeedbackRequest,
        retraining_service: RetrainingService,
        background_tasks: BackgroundTasks,
    ) -> FeedbackResponse:
        reviewer_role = reviewer.get("role", "regular")
        reviewer_id = reviewer.get("user_id")

        if reviewer_role == "admin":
            existing = await self.db.main_scans.find_one({"scan_id": scan_id}, {"_id": 0})
        else:
            existing = await self.db.private_scans.find_one(
                {"scan_id": scan_id, "owner_id": reviewer_id},
                {"_id": 0},
            )
        if existing is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Scan not found",
            )

        now = datetime.now(timezone.utc)
        update_fields: dict = {
            "status": payload.status,
            "doctor_reviewed": True,
            "reviewer_id": reviewer_id,
            "reviewer_role": reviewer_role,
            "updated_at": now,
        }

        if payload.status == "approved":
            update_fields["doctor_correct_class"] = existing["model_predicted_class"]
            update_fields["reason"] = payload.reason
            await self.db.rejections.delete_many({"scan_id": scan_id})
        else:
            update_fields["doctor_correct_class"] = payload.doctor_correct_class
            update_fields["reason"] = payload.reason

            rejection_doc = {
                "rejection_id": uuid4().hex,
                "scan_id": scan_id,
                "model_predicted_class": existing["model_predicted_class"],
                "doctor_correct_class": payload.doctor_correct_class,
                "reason": payload.reason,
                "doctor_id": reviewer_id,
                "reviewer_role": reviewer_role,
                "created_at": now,
                "used_for_rl": False,
            }
            await self.db.rejections.update_one(
                {"scan_id": scan_id},
                {"$set": rejection_doc},
                upsert=True,
            )

        await self.db.main_scans.update_one({"scan_id": scan_id}, {"$set": update_fields})
        owner_id = existing.get("owner_id")
        if owner_id:
            await self.db.private_scans.update_one(
                {"scan_id": scan_id, "owner_id": owner_id},
                {"$set": update_fields},
            )

        rl_job_scheduled = False
        if payload.status == "rejected":
            rl_job_scheduled = await retraining_service.schedule_if_threshold(background_tasks)

        return FeedbackResponse(
            scan_id=scan_id,
            status=payload.status,
            rl_job_scheduled=rl_job_scheduled,
        )

    async def get_history(
        self,
        current_user: dict,
        status_filter: str | None = None,
    ) -> list[HistoryItem]:
        role = current_user.get("role", "regular")
        user_id = current_user.get("user_id")

        def apply_filter(base_query: dict) -> dict:
            if status_filter is not None:
                base_query["status"] = status_filter
            return base_query

        if role == "admin":
            query = apply_filter({})
            docs = (
                await self.db.main_scans.find(query, {"_id": 0})
                .sort("created_at", -1)
                .to_list(length=None)
            )
            return [HistoryItem(**doc) for doc in docs]

        private_query = apply_filter({"owner_id": user_id})
        private_docs = (
            await self.db.private_scans.find(private_query, {"_id": 0})
            .sort("created_at", -1)
            .to_list(length=None)
        )

        if role != "doctor":
            return [HistoryItem(**doc) for doc in private_docs]

        shared_query = apply_filter({})
        shared_docs = (
            await self.db.shared_scans.find(shared_query, {"_id": 0})
            .sort("created_at", -1)
            .to_list(length=None)
        )

        all_docs = private_docs + shared_docs
        all_docs.sort(key=lambda doc: doc.get("created_at", datetime.min), reverse=True)
        return [HistoryItem(**doc) for doc in all_docs]

    async def get_scan_detail(self, current_user: dict, scan_id: str) -> ScanDetailResponse:
        role = current_user.get("role", "regular")
        user_id = current_user.get("user_id")

        scan = None
        if role == "admin":
            scan = await self.db.main_scans.find_one({"scan_id": scan_id}, {"_id": 0})
        else:
            scan = await self.db.private_scans.find_one(
                {"scan_id": scan_id, "owner_id": user_id},
                {"_id": 0},
            )
            if scan is None and role == "doctor":
                scan = await self.db.shared_scans.find_one(
                    {"scan_id": scan_id},
                    {"_id": 0},
                )

        if scan is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Scan not found",
            )
        return ScanDetailResponse(**scan)

    async def submit_correction(
        self,
        scan_id: str,
        reviewer: dict,
        payload: CorrectionRequest,
    ) -> CorrectionResponse:
        reviewer_role = reviewer.get("role", "regular")
        reviewer_id = reviewer.get("user_id")

        if reviewer_role == "admin":
            scan = await self.db.main_scans.find_one({"scan_id": scan_id}, {"_id": 0})
        else:
            scan = await self.db.private_scans.find_one(
                {"scan_id": scan_id, "owner_id": reviewer_id},
                {"_id": 0},
            )

        if scan is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Scan not found",
            )

        now = datetime.now(timezone.utc)
        update_fields = {
            "doctor_correct_class": payload.doctor_correct_class,
            "reason": payload.reason,
            "doctor_reviewed": True,
            "reviewer_id": reviewer_id,
            "reviewer_role": reviewer_role,
            "updated_at": now,
        }

        await self.db.main_scans.update_one({"scan_id": scan_id}, {"$set": update_fields})
        owner_id = scan.get("owner_id")
        if owner_id:
            await self.db.private_scans.update_one(
                {"scan_id": scan_id, "owner_id": owner_id},
                {"$set": update_fields},
            )

        return CorrectionResponse(
            scan_id=scan_id,
            doctor_correct_class=payload.doctor_correct_class,
            reason=payload.reason,
        )

    async def share_scan(
        self,
        scan_id: str,
        current_user: dict,
    ) -> ScanDetailResponse:
        user_id = current_user.get("user_id")
        scan = await self.db.private_scans.find_one(
            {"scan_id": scan_id, "owner_id": user_id},
            {"_id": 0},
        )
        if scan is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Scan not found",
            )

        shared_doc = dict(scan)
        shared_doc["shared_by"] = user_id
        shared_doc["source"] = "shared"
        shared_doc["shared_at"] = datetime.now(timezone.utc)

        await self.db.shared_scans.update_one(
            {"scan_id": scan_id, "shared_by": user_id},
            {"$set": shared_doc},
            upsert=True,
        )
        return ScanDetailResponse(**shared_doc)

    async def get_shared_scans(self) -> list[HistoryItem]:
        docs = (
            await self.db.shared_scans.find({}, {"_id": 0})
            .sort("created_at", -1)
            .to_list(length=None)
        )
        return [HistoryItem(**doc) for doc in docs]
