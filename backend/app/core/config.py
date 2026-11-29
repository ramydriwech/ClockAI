from functools import lru_cache
from pathlib import Path
from typing import Literal

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


BASE_DIR = Path(__file__).resolve().parents[2]


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
    )

    app_name: str = "ClockAI API"
    environment: Literal["local", "staging", "production"] = "local"
    debug: bool = False

    mongo_uri: str = "mongodb://localhost:27017"
    mongo_db_name: str = "clockai"
    use_mock_db: bool = False

    jwt_secret_key: str = "REPLACE_ME"
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 480

    allow_origins: list[str] = Field(default_factory=lambda: ["*"])

    model_checkpoint_last: str = str(BASE_DIR / "artifacts" / "checkpoint_last.pth")
    model_best_weights: str = str(BASE_DIR / "artifacts" / "best_model.pth")
    model_device: str = "auto"

    rl_rejection_threshold: int = 1000
    rl_learning_rate: float = 1e-4
    rl_epochs: int = 2
    rl_batch_size: int = 16

    aws_access_key_id: str | None = None
    aws_secret_access_key: str | None = None
    aws_region: str = "us-east-1"
    s3_bucket_name: str = "clockai-scans"
    s3_public_base_url: str | None = None

    shap_max_evals: int = 128
    shap_background_size: int = 50
    # Balanced reference drawings (30 per CDT score) used as the SHAP background set.
    shap_background_dir: str | None = str(BASE_DIR / "data" / "reference_drawings")
    shap_smoothing_sigma: float = 8.0
    enable_shap: bool = True

    max_upload_image_side: int = 1600
    upload_jpeg_quality: int = 88
    # Convert phone photos into scan-like images before inference (see drawing_normalizer).
    normalize_photo_uploads: bool = True

    email_verification_required: bool = False

    # Demo mode: seed ready-to-use admin / doctor / regular accounts on startup.
    seed_demo_users: bool = False


@lru_cache
def get_settings() -> Settings:
    return Settings()
