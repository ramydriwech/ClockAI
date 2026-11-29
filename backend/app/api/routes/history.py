from fastapi import APIRouter, Depends, Query

from app.api.deps import get_current_user
from app.schemas.scan import HistoryItem, ScanDetailResponse
from app.services.registry import get_service_registry

router = APIRouter(tags=["History"])


@router.get("/history", response_model=list[HistoryItem])
async def get_history(
    status_filter: str | None = Query(default=None, pattern="^(approved|rejected)$"),
    current_user: dict = Depends(get_current_user),
) -> list[HistoryItem]:
    services = get_service_registry()
    return await services.scan_service.get_history(
        current_user=current_user,
        status_filter=status_filter,
    )


@router.get("/history/{scan_id}", response_model=ScanDetailResponse)
async def get_scan_detail(
    scan_id: str,
    current_user: dict = Depends(get_current_user),
) -> ScanDetailResponse:
    services = get_service_registry()
    return await services.scan_service.get_scan_detail(
        current_user=current_user,
        scan_id=scan_id,
    )
