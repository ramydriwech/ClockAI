from fastapi import APIRouter, Depends

from app.api.deps import get_current_user
from app.schemas.notification import NotificationItem
from app.services.registry import get_service_registry

router = APIRouter(prefix="/notifications", tags=["Notifications"])


@router.get("", response_model=list[NotificationItem])
async def list_notifications(
    current_user: dict = Depends(get_current_user),
) -> list[NotificationItem]:
    services = get_service_registry()
    return await services.notification_service.list_notifications(current_user)
