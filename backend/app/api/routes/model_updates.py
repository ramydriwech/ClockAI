from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, status

from app.api.deps import get_current_user, require_roles
from app.services.registry import get_service_registry

router = APIRouter(prefix="/model-updates", tags=["Model Updates"])


@router.get("/status")
async def get_latest_update_status(
    current_user: dict = Depends(get_current_user),
) -> dict:
    del current_user
    services = get_service_registry()
    doc = (
        await services.retraining_service.db.model_update_requests.find({}, {"_id": 0})
        .sort("created_at", -1)
        .limit(1)
        .to_list(length=1)
    )
    if not doc:
        return {"status": "none"}
    return doc[0]


@router.post("/{request_id}/approve")
async def approve_model_update(
    request_id: str,
    background_tasks: BackgroundTasks,
    current_user: dict = Depends(require_roles("admin")),
) -> dict:
    services = get_service_registry()
    try:
        await services.retraining_service.approve_request(
            request_id=request_id,
            approved_by=current_user["user_id"],
            background_tasks=background_tasks,
        )
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(exc),
        ) from exc
    return {"request_id": request_id, "status": "approved"}


@router.post("/{request_id}/reject")
async def reject_model_update(
    request_id: str,
    current_user: dict = Depends(require_roles("admin")),
) -> dict:
    services = get_service_registry()
    try:
        await services.retraining_service.reject_request(
            request_id=request_id,
            rejected_by=current_user["user_id"],
        )
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(exc),
        ) from exc
    return {"request_id": request_id, "status": "rejected"}
