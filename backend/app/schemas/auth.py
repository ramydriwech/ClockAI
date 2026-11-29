from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

UserRole = Literal["admin", "doctor", "regular"]


class SignupRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    full_name: str = Field(min_length=2, max_length=120)
    role: UserRole = "regular"

    @field_validator("password")
    @classmethod
    def password_policy(cls, value: str) -> str:
        if value.lower() == value or value.upper() == value:
            raise ValueError("Password must include mixed case characters")
        if not any(ch.isdigit() for ch in value):
            raise ValueError("Password must include at least one digit")
        return value


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class UserPublic(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    user_id: str
    email: EmailStr
    full_name: str
    email_verified: bool
    role: UserRole


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int
    user: UserPublic
