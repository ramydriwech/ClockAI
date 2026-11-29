from datetime import datetime
from typing import Any

from pydantic import BaseModel


class NotificationItem(BaseModel):
    notification_id: str
    title: str
    message: str
    audience: str
    user_id: str | None = None
    payload: dict[str, Any] | None = None
    created_at: datetime
    read: bool = False
