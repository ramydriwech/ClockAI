from dataclasses import dataclass

from motor.motor_asyncio import AsyncIOMotorDatabase

from app.core.config import get_settings
from app.services.model_service import MobileNetCDTService
from app.services.notification_service import NotificationService
from app.services.retraining_service import RetrainingService
from app.services.scan_service import ScanService
from app.services.shap_service import ShapService
from app.services.storage_service import StorageService


@dataclass
class ServiceRegistry:
    storage_service: StorageService
    model_service: MobileNetCDTService
    shap_service: ShapService
    notification_service: NotificationService
    retraining_service: RetrainingService
    scan_service: ScanService


_registry: ServiceRegistry | None = None


def initialize_service_registry(db: AsyncIOMotorDatabase) -> ServiceRegistry:
    global _registry

    settings = get_settings()
    storage_service = StorageService(settings)
    model_service = MobileNetCDTService(settings)
    shap_service = ShapService(model_service, settings)
    notification_service = NotificationService(db)
    retraining_service = RetrainingService(
        db,
        model_service,
        storage_service,
        notification_service,
        settings,
    )
    scan_service = ScanService(db, model_service, shap_service, storage_service, settings)

    _registry = ServiceRegistry(
        storage_service=storage_service,
        model_service=model_service,
        shap_service=shap_service,
        notification_service=notification_service,
        retraining_service=retraining_service,
        scan_service=scan_service,
    )
    return _registry


def get_service_registry() -> ServiceRegistry:
    if _registry is None:
        raise RuntimeError("Service registry has not been initialized")
    return _registry
