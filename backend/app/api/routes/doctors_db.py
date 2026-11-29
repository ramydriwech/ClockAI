from fastapi import APIRouter, Depends

from app.api.deps import get_current_user, require_roles
from app.schemas.scan import HistoryItem, ScanDetailResponse, ShareScanRequest
from app.services.registry import get_service_registry

router = APIRouter(prefix="/doctors-db", tags=["Doctors DB"])


@router.get("", response_model=list[HistoryItem])
async def list_shared_scans(
    current_user: dict = Depends(require_roles("doctor", "admin")),
) -> list[HistoryItem]:
    del current_user
    services = get_service_registry()
    return await services.scan_service.get_shared_scans()


@router.post("/share", response_model=ScanDetailResponse)
async def share_scan_to_team(
    payload: ShareScanRequest,
    current_user: dict = Depends(get_current_user),
) -> ScanDetailResponse:
    services = get_service_registry()
    return await services.scan_service.share_scan(
        scan_id=payload.scan_id,
        current_user=current_user,
    )
