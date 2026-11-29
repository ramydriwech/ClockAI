"""Seed demo accounts so the app can be tried without any manual setup.

Enabled with SEED_DEMO_USERS=true (see demo/.env.demo). Never enable in production:
the credentials below are public.
"""

import logging

from fastapi import HTTPException
from motor.motor_asyncio import AsyncIOMotorDatabase

from app.schemas.auth import SignupRequest
from app.services.auth_service import signup_user

logger = logging.getLogger(__name__)

DEMO_PASSWORD = "Demo1234"

DEMO_USERS: list[dict[str, str]] = [
    {"email": "admin@clockai.demo", "full_name": "Demo Admin", "role": "admin"},
    {"email": "doctor@clockai.demo", "full_name": "Demo Doctor", "role": "doctor"},
    {"email": "user@clockai.demo", "full_name": "Demo User", "role": "regular"},
]


async def seed_demo_users(db: AsyncIOMotorDatabase) -> None:
    for user in DEMO_USERS:
        if await db.users.find_one({"email": user["email"]}):
            continue
        try:
            await signup_user(db, SignupRequest(password=DEMO_PASSWORD, **user))
        except HTTPException:
            continue
    logger.warning(
        "Demo accounts ready (password %s): %s",
        DEMO_PASSWORD,
        ", ".join(u["email"] for u in DEMO_USERS),
    )
