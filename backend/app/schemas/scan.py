from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

FeedbackStatus = Literal["approved", "rejected"]


class UploadScanResponse(BaseModel):
    scan_id: str
    image_url: str
    model_predicted_class: int
    model_confidence: float
    clinical_meaning: str
    clinical_band: str
    shap_interpretation: dict[str, Any] | str
    shap_image_url: str | None = None
    status: str
    model_probabilities: list[float] | None = None
    doctor_reviewed: bool = False
    photo_normalized: bool = False
    created_at: datetime


class FeedbackRequest(BaseModel):
    status: FeedbackStatus
    doctor_correct_class: int | None = Field(default=None, ge=0, le=5)
    reason: str | None = Field(default=None, max_length=2000)

    @model_validator(mode="after")
    def validate_rejection_fields(self) -> "FeedbackRequest":
        if self.status == "rejected" and self.doctor_correct_class is None:
            raise ValueError("doctor_correct_class is required for rejected feedback")
        return self


class FeedbackResponse(BaseModel):
    scan_id: str
    status: FeedbackStatus
    rl_job_scheduled: bool


class CorrectionRequest(BaseModel):
    doctor_correct_class: int = Field(ge=0, le=5)
    reason: str | None = Field(default=None, max_length=2000)


class CorrectionResponse(BaseModel):
    scan_id: str
    doctor_correct_class: int
    reason: str | None = None


class ShareScanRequest(BaseModel):
    scan_id: str


class HistoryItem(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    scan_id: str
    image_url: str
    model_predicted_class: int
    model_confidence: float
    status: str
    doctor_correct_class: int | None = None
    reason: str | None = None
    source: str | None = None
    shared_by: str | None = None
    model_probabilities: list[float] | None = None
    doctor_reviewed: bool = False
    photo_normalized: bool = False
    created_at: datetime


class ScanDetailResponse(BaseModel):
    scan_id: str
    image_url: str
    model_predicted_class: int
    model_confidence: float
    clinical_meaning: str
    clinical_band: str
    shap_interpretation: dict[str, Any] | str
    shap_image_url: str | None = None
    status: str
    doctor_correct_class: int | None = None
    reason: str | None = None
    source: str | None = None
    shared_by: str | None = None
    model_probabilities: list[float] | None = None
    doctor_reviewed: bool = False
    photo_normalized: bool = False
    created_at: datetime
