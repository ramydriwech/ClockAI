from fastapi import APIRouter

from app.api.routes.auth import router as auth_router
from app.api.routes.doctors_db import router as doctors_db_router
from app.api.routes.history import router as history_router
from app.api.routes.model_updates import router as model_updates_router
from app.api.routes.notifications import router as notifications_router
from app.api.routes.scan import router as scan_router

api_router = APIRouter()
api_router.include_router(auth_router)
api_router.include_router(scan_router)
api_router.include_router(history_router)
api_router.include_router(doctors_db_router)
api_router.include_router(model_updates_router)
api_router.include_router(notifications_router)
