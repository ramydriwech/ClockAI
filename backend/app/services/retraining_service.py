import asyncio
from datetime import datetime, timezone
from uuid import uuid4

from fastapi import BackgroundTasks
from motor.motor_asyncio import AsyncIOMotorDatabase

from app.core.config import Settings, get_settings
from app.services.model_service import MobileNetCDTService
from app.services.notification_service import NotificationService
from app.services.storage_service import StorageService


class RetrainingService:
    _lock = asyncio.Lock()

    def __init__(
        self,
        db: AsyncIOMotorDatabase,
        model_service: MobileNetCDTService,
        storage_service: StorageService,
        notification_service: NotificationService,
        settings: Settings | None = None,
    ) -> None:
        self.db = db
        self.model_service = model_service
        self.storage_service = storage_service
        self.notification_service = notification_service
        self.settings = settings or get_settings()

    async def schedule_if_threshold(self, background_tasks: BackgroundTasks) -> bool:
        del background_tasks
        pending_count = await self.db.rejections.count_documents({"used_for_rl": False})
        if pending_count < self.settings.rl_rejection_threshold:
            return False

        existing = await self.db.model_update_requests.find_one({"status": "pending"})
        if existing is not None:
            return False

        now = datetime.now(timezone.utc)
        request_id = uuid4().hex
        await self.db.model_update_requests.insert_one(
            {
                "request_id": request_id,
                "created_at": now,
                "status": "pending",
                "pending_count": pending_count,
                "source": "doctor_feedback",
            }
        )

        await self.notification_service.notify_admins(
            title="Model update approval required",
            message=f"{pending_count} new corrections await approval.",
            payload={"request_id": request_id, "pending_count": pending_count},
        )

        return True

    async def approve_request(
        self,
        request_id: str,
        approved_by: str,
        background_tasks: BackgroundTasks,
    ) -> None:
        now = datetime.now(timezone.utc)
        update = await self.db.model_update_requests.update_one(
            {"request_id": request_id, "status": "pending"},
            {
                "$set": {
                    "status": "approved",
                    "approved_by": approved_by,
                    "approved_at": now,
                }
            },
        )
        if update.matched_count == 0:
            raise ValueError("Model update request not found or already processed")

        background_tasks.add_task(self.run_retraining_job, request_id)

    async def reject_request(self, request_id: str, rejected_by: str) -> None:
        now = datetime.now(timezone.utc)
        update = await self.db.model_update_requests.update_one(
            {"request_id": request_id, "status": "pending"},
            {
                "$set": {
                    "status": "rejected",
                    "rejected_by": rejected_by,
                    "rejected_at": now,
                }
            },
        )
        if update.matched_count == 0:
            raise ValueError("Model update request not found or already processed")

    async def run_retraining_job(self, request_id: str | None = None) -> None:
        if self._lock.locked():
            return

        async with self._lock:
            now = datetime.now(timezone.utc)
            if request_id is not None:
                await self.db.model_update_requests.update_one(
                    {"request_id": request_id},
                    {"$set": {"status": "running", "started_at": now}},
                )

            rejections = await self.db.rejections.find({"used_for_rl": False}).to_list(length=None)
            if not rejections:
                if request_id is not None:
                    await self.db.model_update_requests.update_one(
                        {"request_id": request_id},
                        {"$set": {"status": "no_samples", "completed_at": now}},
                    )
                return

            samples: list[tuple[bytes, int]] = []
            processed_rejection_ids: list[str] = []

            for rejection in rejections:
                scan = await self.db.main_scans.find_one(
                    {"scan_id": rejection["scan_id"]},
                    {"_id": 0, "image_key": 1},
                )
                if not scan or "image_key" not in scan:
                    continue

                try:
                    image_bytes = await self.storage_service.download_image(scan["image_key"])
                except Exception:
                    continue

                samples.append((image_bytes, int(rejection["doctor_correct_class"])))
                processed_rejection_ids.append(rejection["rejection_id"])

            if not samples:
                if request_id is not None:
                    await self.db.model_update_requests.update_one(
                        {"request_id": request_id},
                        {"$set": {"status": "no_samples", "completed_at": now}},
                    )
                return

            old_model_path = self.model_service.save_model_snapshot("pre_update")
            train_stats = await asyncio.to_thread(
                self.model_service.fine_tune_on_feedback,
                samples,
                self.settings.rl_epochs,
                self.settings.rl_batch_size,
            )

            await self.db.rejections.update_many(
                {"rejection_id": {"$in": processed_rejection_ids}},
                {"$set": {"used_for_rl": True, "rl_processed_at": now}},
            )

            await self.db.model_updates.insert_one(
                {
                    "update_id": uuid4().hex,
                    "created_at": now,
                    "num_samples": len(samples),
                    "source": "doctor_feedback",
                    "stats": train_stats,
                    "old_model_path": old_model_path,
                    "new_model_path": self.settings.model_best_weights,
                }
            )

            if request_id is not None:
                await self.db.model_update_requests.update_one(
                    {"request_id": request_id},
                    {"$set": {"status": "completed", "completed_at": now}},
                )

            await self.notification_service.notify_all(
                title="New AI model available",
                message="A new AI model version is now available.",
                payload={"request_id": request_id},
            )
