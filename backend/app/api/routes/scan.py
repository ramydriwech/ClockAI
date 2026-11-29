from fastapi import APIRouter, BackgroundTasks, Depends, File, UploadFile

from app.api.deps import get_current_user, require_roles
from app.schemas.scan import (
    CorrectionRequest,
    CorrectionResponse,
    FeedbackRequest,
    FeedbackResponse,
    ScanDetailResponse,
    UploadScanResponse,
)
from app.services.registry import get_service_registry

router = APIRouter(tags=["Scan"])


@router.post("/scan/upload", response_model=UploadScanResponse)
async def upload_scan(
    background_tasks: BackgroundTasks,
    image_file: UploadFile = File(...),
    current_user: dict = Depends(get_current_user),
) -> UploadScanResponse:
    del background_tasks
    services = get_service_registry()
    return await services.scan_service.upload_scan(
        user_id=current_user["user_id"],
        user_role=current_user.get("role", "regular"),
        image_file=image_file,
    )


@router.post("/scan/{scan_id}/feedback", response_model=FeedbackResponse)
async def submit_scan_feedback(
    scan_id: str,
    payload: FeedbackRequest,
    background_tasks: BackgroundTasks,
    current_user: dict = Depends(require_roles("doctor", "admin")),
) -> FeedbackResponse:
    services = get_service_registry()
    return await services.scan_service.submit_feedback(
        scan_id=scan_id,
        reviewer=current_user,
        payload=payload,
        retraining_service=services.retraining_service,
        background_tasks=background_tasks,
    )


@router.post("/scan/{scan_id}/correction", response_model=CorrectionResponse)
async def submit_scan_correction(
    scan_id: str,
    payload: CorrectionRequest,
    current_user: dict = Depends(require_roles("doctor", "admin")),
) -> CorrectionResponse:
    services = get_service_registry()
    return await services.scan_service.submit_correction(
        scan_id=scan_id,
        reviewer=current_user,
        payload=payload,
    )


@router.get("/scan/{scan_id}", response_model=ScanDetailResponse)
async def get_scan_detail(
    scan_id: str,
    current_user: dict = Depends(get_current_user),
) -> ScanDetailResponse:
    services = get_service_registry()
    return await services.scan_service.get_scan_detail(
        current_user=current_user,
        scan_id=scan_id,
    )
