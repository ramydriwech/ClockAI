from datetime import timedelta
from uuid import uuid4

from fastapi import HTTPException, status
from motor.motor_asyncio import AsyncIOMotorDatabase
from pymongo.errors import DuplicateKeyError

from app.core.config import get_settings
from app.core.security import create_access_token, get_password_hash, verify_password
from app.schemas.auth import LoginRequest, SignupRequest, TokenResponse, UserPublic


def _to_user_public(user_doc: dict) -> UserPublic:
    return UserPublic(
        user_id=user_doc["user_id"],
        email=user_doc["email"],
        full_name=user_doc["full_name"],
        email_verified=user_doc["email_verified"],
        role=user_doc.get("role", "regular"),
    )


async def signup_user(db: AsyncIOMotorDatabase, payload: SignupRequest) -> UserPublic:
    settings = get_settings()
    email = payload.email.lower().strip()

    user_doc = {
        "user_id": uuid4().hex,
        "email": email,
        "full_name": payload.full_name.strip(),
        "password_hash": get_password_hash(payload.password),
        "email_verified": not settings.email_verification_required,
        "verification_token": uuid4().hex if settings.email_verification_required else None,
        "role": payload.role,
    }

    try:
        await db.users.insert_one(user_doc)
    except DuplicateKeyError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Email already registered",
        ) from exc

    return _to_user_public(user_doc)


async def login_user(db: AsyncIOMotorDatabase, payload: LoginRequest) -> TokenResponse:
    settings = get_settings()
    email = payload.email.lower().strip()

    user_doc = await db.users.find_one({"email": email})
    if user_doc is None or not verify_password(payload.password, user_doc["password_hash"]):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password",
        )

    if settings.email_verification_required and not user_doc.get("email_verified", False):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Email verification required",
        )

    expires_delta = timedelta(minutes=settings.access_token_expire_minutes)
    token = create_access_token(user_doc["user_id"], expires_delta=expires_delta)

    return TokenResponse(
        access_token=token,
        expires_in=settings.access_token_expire_minutes * 60,
        user=_to_user_public(user_doc),
    )


async def verify_email(db: AsyncIOMotorDatabase, token: str) -> bool:
    update = await db.users.update_one(
        {"verification_token": token},
        {
            "$set": {"email_verified": True},
            "$unset": {"verification_token": ""},
        },
    )
    return update.modified_count > 0
