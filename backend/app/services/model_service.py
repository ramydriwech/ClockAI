import io
import logging
import shutil
from dataclasses import dataclass
from datetime import datetime, timezone
import os
from pathlib import Path
from typing import Sequence

import numpy as np
import torch
from PIL import Image, ImageOps
from torch import nn
from torch.cuda.amp import GradScaler, autocast
from torch.optim import Adam
from torch.utils.data import DataLoader, Dataset
from torchvision import transforms
from torchvision.models import MobileNet_V3_Large_Weights, mobilenet_v3_large

from app.core.config import Settings, get_settings

logger = logging.getLogger(__name__)


@dataclass
class InferenceResult:
    predicted_class: int
    confidence: float
    probabilities: list[float]


class _FeedbackDataset(Dataset):
    def __init__(self, samples: Sequence[tuple[bytes, int]], transform: transforms.Compose) -> None:
        self.samples = samples
        self.transform = transform

    def __len__(self) -> int:
        return len(self.samples)

    def __getitem__(self, index: int) -> tuple[torch.Tensor, torch.Tensor]:
        image_bytes, label = self.samples[index]
        image = Image.open(io.BytesIO(image_bytes))
        image = ImageOps.exif_transpose(image).convert("L")
        tensor = self.transform(image)
        return tensor, torch.tensor(label, dtype=torch.long)


class MobileNetCDTService:
    def __init__(self, settings: Settings | None = None) -> None:
        self.settings = settings or get_settings()
        self.device = self._resolve_device(self.settings.model_device)

        self.transform = transforms.Compose(
            [
                transforms.Resize((224, 224)),
                transforms.Grayscale(num_output_channels=3),
                transforms.ToTensor(),
                transforms.Normalize(
                    mean=[0.485, 0.456, 0.406],
                    std=[0.229, 0.224, 0.225],
                ),
            ]
        )

        self._raw_model = self._build_model()
        self._raw_model.to(self.device)
        self._load_checkpoint_if_available()
        self.model = self._maybe_compile(self._raw_model)
        self._is_compiled = self.model is not self._raw_model
        self.model.eval()

        self.total_params = sum(p.numel() for p in self._raw_model.parameters())
        self.trainable_params = sum(
            p.numel() for p in self._raw_model.parameters() if p.requires_grad
        )

        logger.info(
            "ClockAI model ready: trainable=%s total=%s device=%s",
            self.trainable_params,
            self.total_params,
            self.device,
        )

    def _resolve_device(self, requested_device: str) -> torch.device:
        if requested_device == "auto":
            return torch.device("cuda" if torch.cuda.is_available() else "cpu")
        return torch.device(requested_device)

    def _build_model(self) -> nn.Module:
        model = mobilenet_v3_large(weights=MobileNet_V3_Large_Weights.IMAGENET1K_V1)

        model.classifier = nn.Sequential(
            nn.Linear(960, 1280),
            nn.Hardswish(inplace=True),
            nn.Dropout(p=0.2, inplace=True),
            nn.Linear(1280, 6),
        )

        for parameter in model.parameters():
            parameter.requires_grad = False

        for block_index in range(14, 17):
            for parameter in model.features[block_index].parameters():
                parameter.requires_grad = True

        for parameter in model.classifier.parameters():
            parameter.requires_grad = True

        return model

    def _clean_state_dict(self, state_dict: dict[str, torch.Tensor]) -> dict[str, torch.Tensor]:
        return {key.replace("_orig_mod.", ""): value for key, value in state_dict.items()}

    def _extract_state_dict(self, payload: object) -> dict[str, torch.Tensor]:
        if isinstance(payload, dict):
            for candidate_key in ("model_state_dict", "state_dict", "model"):
                candidate = payload.get(candidate_key)
                if isinstance(candidate, dict):
                    return self._clean_state_dict(candidate)
            if all(hasattr(value, "shape") for value in payload.values()):
                return self._clean_state_dict(payload)  # type: ignore[arg-type]
        raise ValueError("Unsupported checkpoint format")

    def _load_checkpoint_if_available(self) -> None:
        checkpoint_paths = [
            Path(self.settings.model_checkpoint_last),
            Path(self.settings.model_best_weights),
        ]

        for path in checkpoint_paths:
            if not path.exists():
                continue

            checkpoint = torch.load(path, map_location=self.device)
            state_dict = self._extract_state_dict(checkpoint)
            missing, unexpected = self._raw_model.load_state_dict(state_dict, strict=False)
            logger.info(
                "Loaded checkpoint %s (missing=%s unexpected=%s)",
                path,
                len(missing),
                len(unexpected),
            )
            return

        logger.warning("No checkpoint found; model using ImageNet-initialized weights")

    def _maybe_compile(self, model: nn.Module) -> nn.Module:
        if not hasattr(torch, "compile"):
            return model

        # TorchInductor on Windows CPU requires MSVC compiler (cl.exe).
        # If unavailable, keep eager mode to avoid 500s at first inference.
        if os.name == "nt" and self.device.type == "cpu" and shutil.which("cl") is None:
            logger.warning("Skipping torch.compile: MSVC compiler (cl.exe) not found")
            return model

        try:
            return torch.compile(model, mode="reduce-overhead")
        except Exception as exc:  # pragma: no cover - runtime environment dependent
            logger.warning("torch.compile unavailable: %s", exc)
            return model

    def preprocess_tensor(self, image_bytes: bytes) -> torch.Tensor:
        image = Image.open(io.BytesIO(image_bytes))
        image = ImageOps.exif_transpose(image).convert("L")
        return self.transform(image)

    def load_grayscale_array(self, image_bytes: bytes) -> np.ndarray:
        image = Image.open(io.BytesIO(image_bytes))
        image = ImageOps.exif_transpose(image).convert("L").resize((224, 224))
        return np.asarray(image, dtype=np.float32) / 255.0

    def predict(self, image_bytes: bytes) -> InferenceResult:
        tensor = self.preprocess_tensor(image_bytes).unsqueeze(0).to(self.device)

        with torch.inference_mode():
            try:
                logits = self.model(tensor)
            except Exception as exc:
                if self._is_compiled:
                    logger.warning(
                        "Compiled inference failed. Falling back to eager mode: %s",
                        exc,
                    )
                    self.model = self._raw_model
                    self.model.eval()
                    self._is_compiled = False
                    logits = self.model(tensor)
                else:
                    raise
            probabilities = torch.softmax(logits, dim=1).squeeze(0)

        predicted_class = int(torch.argmax(probabilities).item())
        confidence = float(probabilities[predicted_class].item())

        return InferenceResult(
            predicted_class=predicted_class,
            confidence=confidence,
            probabilities=probabilities.detach().cpu().tolist(),
        )

    def fine_tune_on_feedback(
        self,
        samples: Sequence[tuple[bytes, int]],
        epochs: int,
        batch_size: int,
    ) -> dict:
        if not samples:
            return {"trained": False, "reason": "No samples"}

        dataset = _FeedbackDataset(samples, self.transform)
        loader = DataLoader(
            dataset,
            batch_size=max(1, min(batch_size, len(dataset))),
            shuffle=True,
            num_workers=0,
            pin_memory=self.device.type == "cuda",
        )

        criterion = nn.CrossEntropyLoss()
        optimizer = Adam(
            (param for param in self._raw_model.parameters() if param.requires_grad),
            lr=self.settings.rl_learning_rate,
            weight_decay=1e-4,
        )

        use_amp = self.device.type == "cuda"
        scaler = GradScaler(enabled=use_amp)

        self._raw_model.train()
        total_loss = 0.0
        total_samples = 0

        for _ in range(max(1, epochs)):
            for images, labels in loader:
                images = images.to(self.device, non_blocking=True)
                labels = labels.to(self.device, non_blocking=True)
                optimizer.zero_grad(set_to_none=True)

                if use_amp:
                    with autocast():
                        logits = self._raw_model(images)
                        loss = criterion(logits, labels)
                    scaler.scale(loss).backward()
                    scaler.step(optimizer)
                    scaler.update()
                else:
                    logits = self._raw_model(images)
                    loss = criterion(logits, labels)
                    loss.backward()
                    optimizer.step()

                batch_size_now = labels.size(0)
                total_loss += float(loss.item()) * batch_size_now
                total_samples += batch_size_now

        self._raw_model.eval()
        self._save_checkpoint(self.settings.model_checkpoint_last, optimizer=optimizer)
        self._save_checkpoint(self.settings.model_best_weights)

        avg_loss = total_loss / max(1, total_samples)
        return {
            "trained": True,
            "samples": len(samples),
            "epochs": epochs,
            "avg_loss": round(avg_loss, 6),
        }

    def _save_checkpoint(self, path_str: str, optimizer: Adam | None = None) -> None:
        path = Path(path_str)
        path.parent.mkdir(parents=True, exist_ok=True)

        checkpoint = {
            "saved_at": datetime.now(timezone.utc).isoformat(),
            "model_state_dict": self._clean_state_dict(self._raw_model.state_dict()),
        }
        if optimizer is not None:
            checkpoint["optimizer_state_dict"] = optimizer.state_dict()

        torch.save(checkpoint, path)

    def save_model_snapshot(self, label: str | None = None) -> str:
        source = Path(self.settings.model_best_weights)
        if not source.exists():
            return ""

        timestamp = datetime.now(timezone.utc).strftime("%Y%m%d_%H%M%S")
        suffix = label or "snapshot"
        dest = Path("artifacts/model_history") / f"{timestamp}_{suffix}.pth"
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, dest)
        return str(dest)

    def get_explainable_model(self) -> nn.Module:
        return self._raw_model
