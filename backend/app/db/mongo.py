from collections.abc import AsyncIterator
import logging
from typing import Any

from motor.motor_asyncio import AsyncIOMotorClient, AsyncIOMotorDatabase

from app.core.config import get_settings

try:
    from mongomock_motor import AsyncMongoMockClient
except Exception:  # pragma: no cover - optional dependency during import resolution
    AsyncMongoMockClient = None

logger = logging.getLogger(__name__)

_client: Any | None = None
_db: AsyncIOMotorDatabase | None = None


async def connect_to_mongo() -> AsyncIOMotorDatabase:
    global _client, _db
    settings = get_settings()

    if settings.use_mock_db:
        if AsyncMongoMockClient is None:
            raise RuntimeError(
                "USE_MOCK_DB=true requires mongomock-motor to be installed"
            )
        _client = AsyncMongoMockClient()
        _db = _client[settings.mongo_db_name]
        await ensure_indexes(_db)
        logger.warning("Using mock MongoDB client (USE_MOCK_DB=true)")
        return _db

    _client = AsyncIOMotorClient(
        settings.mongo_uri,
        uuidRepresentation="standard",
        serverSelectionTimeoutMS=5000,
    )
    _db = _client[settings.mongo_db_name]

    try:
        await _client.admin.command("ping")
    except Exception as exc:
        if settings.environment == "local" and AsyncMongoMockClient is not None:
            logger.warning(
                "MongoDB unavailable at %s. Falling back to mock MongoDB client for local development.",
                settings.mongo_uri,
            )
            _client = AsyncMongoMockClient()
            _db = _client[settings.mongo_db_name]
        else:
            raise RuntimeError(
                f"Failed to connect to MongoDB at {settings.mongo_uri}."
            ) from exc

    await ensure_indexes(_db)
    return _db


async def close_mongo_connection() -> None:
    global _client, _db
    if _client is not None:
        close_method = getattr(_client, "close", None)
        if callable(close_method):
            close_method()
    _client = None
    _db = None


def get_database() -> AsyncIOMotorDatabase:
    if _db is None:
        raise RuntimeError("MongoDB is not initialized")
    return _db


async def database_lifespan() -> AsyncIterator[None]:
    await connect_to_mongo()
    try:
        yield
    finally:
        await close_mongo_connection()


async def ensure_indexes(db: AsyncIOMotorDatabase) -> None:
    await db.users.create_index("email", unique=True)
    await db.users.create_index("user_id", unique=True)
    await db.users.create_index("verification_token")

    await db.private_scans.create_index("scan_id")
    await db.private_scans.create_index([("owner_id", 1), ("created_at", -1)])
    await db.private_scans.create_index("status")

    await db.main_scans.create_index("scan_id", unique=True)
    await db.main_scans.create_index([("created_at", -1)])
    await db.main_scans.create_index("status")

    await db.shared_scans.create_index("scan_id")
    await db.shared_scans.create_index("shared_by")
    await db.shared_scans.create_index([("created_at", -1)])

    await db.rejections.create_index("rejection_id", unique=True)
    await db.rejections.create_index("scan_id", unique=True)
    await db.rejections.create_index("used_for_rl")
    await db.rejections.create_index([("doctor_id", 1), ("created_at", -1)])

    await db.model_updates.create_index("created_at")
    await db.model_update_requests.create_index("request_id", unique=True)
    await db.model_update_requests.create_index("status")
    await db.model_update_requests.create_index("created_at")

    await db.notifications.create_index("notification_id", unique=True)
    await db.notifications.create_index("audience")
    await db.notifications.create_index("user_id")
    await db.notifications.create_index("created_at")
