from datetime import datetime, timezone
from uuid import uuid4

from motor.motor_asyncio import AsyncIOMotorDatabase


class NotificationService:
    def __init__(self, db: AsyncIOMotorDatabase) -> None:
        self.db = db

    async def notify_admins(self, title: str, message: str, payload: dict | None = None) -> str:
        return await self._insert(
            title=title,
            message=message,
            audience="admin",
            payload=payload,
        )

    async def notify_all(self, title: str, message: str, payload: dict | None = None) -> str:
        return await self._insert(
            title=title,
            message=message,
            audience="all",
            payload=payload,
        )

    async def list_notifications(self, current_user: dict, limit: int = 50) -> list[dict]:
        role = current_user.get("role", "regular")
        user_id = current_user.get("user_id")
        query = {
            "$or": [
                {"audience": "all"},
                {"audience": role},
                {"user_id": user_id},
            ]
        }
        docs = (
            await self.db.notifications.find(query, {"_id": 0})
            .sort("created_at", -1)
            .limit(limit)
            .to_list(length=limit)
        )
        return docs

    async def _insert(
        self,
        title: str,
        message: str,
        audience: str,
        payload: dict | None = None,
        user_id: str | None = None,
    ) -> str:
        now = datetime.now(timezone.utc)
        notification_id = uuid4().hex
        await self.db.notifications.insert_one(
            {
                "notification_id": notification_id,
                "title": title,
                "message": message,
                "audience": audience,
                "user_id": user_id,
                "payload": payload or {},
                "created_at": now,
                "read": False,
            }
        )
        return notification_id
