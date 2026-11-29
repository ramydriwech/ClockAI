"""Make phone photos of clock drawings look like the scans the model was trained on.

The training data (Kaggle "classed-cdt") consists of clean, high-contrast scans:
black ink on a white background, tightly cropped around the drawing. A phone
photo of the same drawing differs in ways the model was never exposed to:
grey/yellow paper, uneven lighting and shadows, the table around the sheet,
large empty margins. This module removes those differences:

1. flat-field correction  -> removes illumination gradients, shadows and the
                             dark surroundings of the sheet
2. ink segmentation       -> Otsu threshold on the corrected image
3. clean-up               -> drops specks and blobs touching the photo border
                             (sheet edges, table, fingers)
4. tight crop             -> crop to the drawing with a small margin, like the
                             training scans

Images that already look like scans are returned unchanged, so dataset images
are not altered.
"""

from __future__ import annotations

import io
from dataclasses import dataclass

import numpy as np
from PIL import Image, ImageOps
from scipy import ndimage

WORK_MAX_SIDE = 1024          # processing resolution (model input is 224 px)
SCAN_MIDTONE_MAX = 0.06       # scans are near-binary: few grey pixels
SCAN_BACKGROUND_MIN = 225     # ... on a bright white background
CROP_MARGIN = 0.03            # margin around the drawing (fraction of size)
MIN_COMPONENT_FRAC = 2e-5     # specks smaller than this fraction are noise


@dataclass
class NormalizationResult:
    image: Image.Image   # grayscale ("L") image ready for the model
    applied: bool        # False when the input already looked like a scan


def looks_like_scan(gray: np.ndarray) -> bool:
    midtones = float(((gray > 40) & (gray < 215)).mean())
    background = float(np.percentile(gray, 75))
    return midtones < SCAN_MIDTONE_MAX and background >= SCAN_BACKGROUND_MIN


def _otsu_threshold(values: np.ndarray) -> float:
    hist, edges = np.histogram(values, bins=256, range=(0.0, 1.0))
    hist = hist.astype(np.float64)
    centers = (edges[:-1] + edges[1:]) / 2
    weight_bg = np.cumsum(hist)
    weight_fg = weight_bg[-1] - weight_bg
    cum_mean = np.cumsum(hist * centers)
    mean_bg = cum_mean / np.maximum(weight_bg, 1e-9)
    mean_fg = (cum_mean[-1] - cum_mean) / np.maximum(weight_fg, 1e-9)
    between = weight_bg * weight_fg * (mean_bg - mean_fg) ** 2
    return float(centers[int(np.argmax(between))])


def _find_sheet(background: np.ndarray, band: int) -> np.ndarray | None:
    """Mask of the paper sheet (shrunk by `band` px), or None if not detectable.

    `background` is the ink-free (closed, un-blurred) image. The brightest large
    region is a sheet candidate; it is accepted only if a *sharp* step separates
    it from its surroundings (a paper edge), not a smooth lighting gradient.
    The step is measured between two bands just inside and just outside the
    candidate's edge.
    """
    norm = background / max(float(background.max()), 1.0)
    bright = norm > _otsu_threshold(norm)
    labels, count = ndimage.label(bright)
    if not count:
        return None
    sizes = ndimage.sum(bright, labels, index=np.arange(1, count + 1))
    sheet = ndimage.binary_fill_holes(labels == int(np.argmax(sizes)) + 1)
    if not 0.10 < float(sheet.mean()) < 0.97:
        return None

    core = ndimage.binary_erosion(sheet, iterations=band)
    inner = sheet & ~core
    outer = ndimage.binary_dilation(sheet, iterations=band) & ~sheet
    if not inner.any() or not outer.any() or not core.any():
        return None
    step = float(np.median(background[inner]) - np.median(background[outer]))
    return core if step > 25 else None


def normalize_drawing(image: Image.Image) -> NormalizationResult:
    gray_img = ImageOps.exif_transpose(image).convert("L")
    gray_img.thumbnail((WORK_MAX_SIDE, WORK_MAX_SIDE))
    gray = np.asarray(gray_img, dtype=np.float32)

    if looks_like_scan(gray):
        return NormalizationResult(gray_img, applied=False)

    h, w = gray.shape
    k = max(15, int(max(h, w) * 0.04)) | 1  # odd kernel, wider than pen strokes

    # 1. Flat-field: estimate the paper/background brightness by removing the
    #    thin dark strokes (closing), then divide it out.
    ink_free = ndimage.grey_closing(gray, size=(k, k))     # strokes removed, edges kept
    background = ndimage.gaussian_filter(ink_free, sigma=k / 2)
    flat = np.clip(gray / np.maximum(background, 1.0), 0.0, 1.0)

    # 2. Ink = pixels clearly darker than their local background.
    threshold = min(_otsu_threshold(flat), 0.85)
    ink = flat < threshold

    # 2b. If the sheet of paper is visible on a darker surface, keep only ink
    #     inside the sheet: its edge would otherwise be detected as a frame.
    sheet = _find_sheet(ink_free, band=max(3, k // 2))
    if sheet is not None:
        ink &= sheet

    # 3. Clean-up: drop tiny specks and anything touching the photo border.
    labels, count = ndimage.label(ink, structure=np.ones((3, 3)))
    if count:
        sizes = ndimage.sum(ink, labels, index=np.arange(1, count + 1))
        keep = sizes >= MIN_COMPONENT_FRAC * h * w
        border_labels = np.unique(
            np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]])
        )
        for lbl in border_labels:
            if lbl:
                keep[lbl - 1] = False
        ink = keep[labels - 1] & (labels > 0)

    if not ink.any():  # nothing recognisable: fall back to the plain grayscale
        return NormalizationResult(gray_img, applied=False)

    # 4. Render black ink on white and crop tightly around the drawing.
    rendered = np.where(ink, 0, 255).astype(np.uint8)
    ys, xs = np.nonzero(ink)
    my, mx = int(h * CROP_MARGIN), int(w * CROP_MARGIN)
    top, bottom = max(0, ys.min() - my), min(h, ys.max() + my + 1)
    left, right = max(0, xs.min() - mx), min(w, xs.max() + mx + 1)
    cropped = Image.fromarray(rendered[top:bottom, left:right], mode="L")
    return NormalizationResult(cropped, applied=True)


def normalize_drawing_bytes(image_bytes: bytes, quality: int = 92) -> tuple[bytes, bool]:
    """Bytes-in/bytes-out wrapper used by the upload pipeline."""
    result = normalize_drawing(Image.open(io.BytesIO(image_bytes)))
    if not result.applied:
        return image_bytes, False
    out = io.BytesIO()
    result.image.save(out, format="JPEG", quality=quality, optimize=True)
    return out.getvalue(), True
