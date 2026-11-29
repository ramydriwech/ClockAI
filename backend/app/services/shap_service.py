import io
import logging
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import torch
from PIL import Image
from scipy import ndimage

from app.core.config import Settings, get_settings
from app.services.model_service import MobileNetCDTService

try:
    import shap
except Exception:  # pragma: no cover - depends on environment
    shap = None

logger = logging.getLogger(__name__)


@dataclass
class ShapResult:
    interpretation: dict
    overlay_bytes: bytes | None


class ShapService:
    def __init__(
        self,
        model_service: MobileNetCDTService,
        settings: Settings | None = None,
    ) -> None:
        self.model_service = model_service
        self.settings = settings or get_settings()
        self.device = model_service.device

        self._explainer = None
        self._shap_enabled = shap is not None and self.settings.enable_shap
        self._background = self._load_background()

    def explain(self, image_bytes: bytes, predicted_class: int) -> ShapResult:
        if not self._shap_enabled:
            return ShapResult(
                interpretation={
                    "summary": "SHAP unavailable in current runtime."
                },
                overlay_bytes=None,
            )

        try:
            input_tensor = self.model_service.preprocess_tensor(image_bytes).unsqueeze(0).to(self.device)
            # Explain only the top-ranked output (= the predicted class): ~6x faster than
            # computing attributions for all six classes and discarding five of them.
            shap_values, ranked = self._get_explainer().shap_values(
                input_tensor,
                nsamples=self.settings.shap_max_evals,
                ranked_outputs=1,
                output_rank_order="max",
            )
            if int(np.asarray(ranked)[0][0]) != predicted_class:
                raise ValueError("SHAP top-ranked output differs from the predicted class")
            shap_map = self._extract_shap_map(shap_values, 0)
            shap_map = self._smooth_map(shap_map)
            importance_map = self._build_importance_map(shap_map)
            gray_image = self.model_service.load_grayscale_array(image_bytes)
            overlay_bytes = self._create_overlay_png(gray_image, shap_map)
            interpretation = self._build_interpretation(importance_map, shap_map)
            return ShapResult(interpretation=interpretation, overlay_bytes=overlay_bytes)
        except Exception as exc:  # pragma: no cover - highly runtime dependent
            logger.exception("SHAP explanation generation failed")
            return ShapResult(
                interpretation={
                    "summary": "SHAP explanation failed for this image.",
                    "error": str(exc),
                },
                overlay_bytes=None,
            )

    def _get_explainer(self):
        if self._explainer is None:
            self._explainer = shap.GradientExplainer(
                self.model_service.get_explainable_model(),
                self._background,
            )
        return self._explainer

    def _extract_shap_map(self, shap_values: object, output_index: int) -> np.ndarray:
        """Signed (H, W) map for one explained output (`output_index` into the returned outputs)."""
        class_values: np.ndarray

        if isinstance(shap_values, list):
            class_values = np.array(shap_values[output_index])[0]
        else:
            raw_values = np.array(shap_values)
            if raw_values.ndim == 5:
                class_values = raw_values[0, :, :, :, output_index]
            elif raw_values.ndim == 4:
                class_values = raw_values[0]
            elif raw_values.ndim == 3:
                class_values = raw_values
            else:
                raise ValueError("Unexpected SHAP output shape")

        if class_values.ndim == 3:
            shap_map = class_values.mean(axis=0)
        elif class_values.ndim == 2:
            shap_map = class_values
        else:
            raise ValueError("Unexpected class SHAP shape")

        return shap_map.astype(np.float32)

    def _build_importance_map(self, shap_map: np.ndarray) -> np.ndarray:
        importance = np.abs(shap_map)
        max_value = float(importance.max())
        if max_value > 0:
            importance /= max_value
        return importance.astype(np.float32)

    def _smooth_map(self, shap_map: np.ndarray) -> np.ndarray:
        """Gaussian smoothing in float precision.

        SHAP maps are sparse, signed spikes; smoothing must keep zero at zero.
        (Quantising to 8 bits before blurring made the rounding error dominate
        the smoothed map and shifted it uniformly negative.)
        """
        sigma = float(self.settings.shap_smoothing_sigma) / 2
        if sigma <= 0:
            return shap_map
        return ndimage.gaussian_filter(shap_map.astype(np.float32), sigma=sigma)

    # 3×3 grid over the drawing, named by the clock positions they cover.
    _REGIONS = (
        ("top_left", "10–11 o'clock"), ("top", "12 o'clock"), ("top_right", "1–2 o'clock"),
        ("left", "9 o'clock"), ("center", "the centre and hands"), ("right", "3 o'clock"),
        ("bottom_left", "7–8 o'clock"), ("bottom", "6 o'clock"), ("bottom_right", "4–5 o'clock"),
    )

    def _build_interpretation(self, importance_map: np.ndarray, signed_map: np.ndarray | None = None) -> dict:
        """Summarise where the evidence lies (share of |SHAP| mass per region) and its sign."""
        h, w = importance_map.shape
        total = float(importance_map.sum()) or 1.0
        region_scores: dict[str, float] = {}
        for index, (key, _) in enumerate(self._REGIONS):
            row, col = divmod(index, 3)
            cell = importance_map[row * h // 3 : (row + 1) * h // 3, col * w // 3 : (col + 1) * w // 3]
            region_scores[key] = float(cell.sum() / total)

        dominant_region = max(region_scores, key=region_scores.get)
        share = region_scores[dominant_region]
        label = dict(self._REGIONS)[dominant_region]
        if share >= 0.25:
            where = f"The evidence is concentrated around {label} ({share:.0%} of the attribution)."
        elif share >= 0.16:
            where = f"Most of the evidence lies around {label} ({share:.0%} of the attribution)."
        else:
            where = f"The evidence is spread across the drawing; the largest share ({share:.0%}) is around {label}."

        support_ratio = None
        how = ""
        if signed_map is not None:
            positive = float(np.clip(signed_map, 0, None).sum())
            negative = float(np.clip(-signed_map, 0, None).sum())
            if positive + negative > 0:
                support_ratio = positive / (positive + negative)
                how = (
                    f" {support_ratio:.0%} of it supports the predicted score; "
                    f"the rest (shown in blue) argues against it."
                )

        return {
            "summary": where + how,
            "dominant_region": dominant_region,
            "focus_label": label,
            "support_ratio": support_ratio,
            "global_importance": float(importance_map.mean()),
            "region_scores": region_scores,
        }

    # Signed SHAP overlay colours: red supports the prediction, blue contradicts it.
    _SUPPORT_RGB = np.array([214, 48, 49], dtype=np.float32)
    _CONTRADICT_RGB = np.array([33, 102, 172], dtype=np.float32)
    _OVERLAY_SIZE = 448

    def _create_overlay_png(self, gray_image: np.ndarray, shap_map: np.ndarray) -> bytes:
        """Single square image: the drawing (faded) with the signed SHAP map blended on top."""
        scale = float(np.percentile(np.abs(shap_map), 99.5)) or 1.0   # robust to single outliers
        signed = np.clip(shap_map / scale, -1.0, 1.0)
        strength = np.clip((np.abs(signed) - 0.12) / 0.88, 0.0, 1.0)  # hide near-zero noise
        alpha = (0.85 * strength ** 0.8)[..., None]
        color = np.where(signed[..., None] >= 0, self._SUPPORT_RGB, self._CONTRADICT_RGB)

        base = (0.55 + 0.45 * np.clip(gray_image, 0.0, 1.0)) * 255.0   # fade ink so colours read clearly
        base_rgb = np.repeat(base[..., None], 3, axis=2)
        blended = base_rgb * (1 - alpha) + color * alpha

        image = Image.fromarray(np.clip(blended, 0, 255).astype(np.uint8), mode="RGB")
        image = image.resize((self._OVERLAY_SIZE, self._OVERLAY_SIZE), Image.BICUBIC)
        output = io.BytesIO()
        image.save(output, format="PNG", optimize=True)
        return output.getvalue()

    def _load_background(self) -> torch.Tensor:
        if not self._shap_enabled:
            return self._zero_background()

        background_dir = self.settings.shap_background_dir
        if not background_dir:
            return self._zero_background()

        path = Path(background_dir)
        if not path.exists():
            logger.warning("SHAP background directory not found: %s", path)
            return self._zero_background()

        images = self._collect_background_images(path)
        if not images:
            logger.warning("No SHAP background images found in %s", path)
            return self._zero_background()

        tensors: list[torch.Tensor] = []
        for image_path in images[: self.settings.shap_background_size]:
            try:
                image_bytes = image_path.read_bytes()
                tensor = self.model_service.preprocess_tensor(image_bytes)
                tensors.append(tensor)
            except Exception as exc:  # pragma: no cover - depends on input set
                logger.warning("Skipping SHAP background image %s: %s", image_path, exc)

        if not tensors:
            return self._zero_background()

        background = torch.stack(tensors).to(self.device)
        target_size = self.settings.shap_background_size
        if background.size(0) < target_size:
            padding = torch.zeros(
                (target_size - background.size(0), 3, 224, 224),
                dtype=torch.float32,
                device=self.device,
            )
            background = torch.cat([background, padding], dim=0)

        return background

    def _zero_background(self) -> torch.Tensor:
        return torch.zeros(
            (self.settings.shap_background_size, 3, 224, 224),
            dtype=torch.float32,
            device=self.device,
        )

    def _collect_background_images(self, path: Path) -> list[Path]:
        """Background images interleaved across class folders (0, 1, ..., 5, 0, 1, ...).

        Taking the first N of a plain sorted list would only use class-0 drawings,
        biasing every explanation; interleaving gives a balanced reference set.
        """
        patterns = {".png", ".jpg", ".jpeg", ".bmp", ".tif", ".tiff"}
        groups: dict[Path, list[Path]] = {}
        for image in sorted(path.rglob("*")):
            if image.suffix.lower() in patterns:
                groups.setdefault(image.parent, []).append(image)
        interleaved: list[Path] = []
        for row in range(max((len(g) for g in groups.values()), default=0)):
            interleaved.extend(g[row] for g in groups.values() if row < len(g))
        return interleaved
