"""Measure how photo normalisation affects predictions.

Takes N drawings per class from a labelled folder (class sub-folders 0..5),
renders a simulated phone photo of each one, and compares model accuracy for:

  scan            original dataset image            (pipeline as before)
  scan+norm       original image + normaliser       (must not hurt scans)
  photo           simulated phone photo             (pipeline as before)
  photo+norm      simulated phone photo + normaliser

Usage (from backend/):
    python -m scripts.eval_photo_normalization --data data/reference_drawings --per-class 30

`--data` can also point at the dataset's full `valid/` folder downloaded from Kaggle.
"""

from __future__ import annotations

import argparse
import io
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

from app.core.config import get_settings
from app.services.model_service import MobileNetCDTService
from app.utils.drawing_normalizer import normalize_drawing_bytes
from app.utils.image_utils import compress_scan_image


def simulate_phone_photo(drawing: Image.Image, rng: random.Random) -> bytes:
    """Render a drawing as if photographed on paper lying on a table."""
    d = np.asarray(drawing.convert("L"), dtype=np.float32) / 255.0  # 1 = paper, 0 = ink
    h, w = d.shape

    # Sheet of paper with margins around the drawing; ink is dark grey, paper off-white.
    pad = int(max(h, w) * rng.uniform(0.15, 0.35))
    paper_level, ink_level = rng.uniform(195, 235), rng.uniform(35, 85)
    sheet = np.full((h + 2 * pad, w + 2 * pad), paper_level, np.float32)
    sheet[pad:pad + h, pad:pad + w] = ink_level + d * (paper_level - ink_level)
    sheet_img = Image.fromarray(sheet.astype(np.uint8)).rotate(
        rng.uniform(-8, 8), resample=Image.BICUBIC, expand=True, fillcolor=0
    )
    sheet_mask = sheet_img.point(lambda v: 255 if v > 0 else 0)

    # Table around the sheet.
    sw, sh = sheet_img.size
    border = int(max(sw, sh) * rng.uniform(0.06, 0.15))
    table = Image.new("L", (sw + 2 * border, sh + 2 * border), int(rng.uniform(60, 130)))
    table.paste(sheet_img, (border, border), sheet_mask)
    photo = np.asarray(table, dtype=np.float32)

    # Half of the photos: the sheet runs off the frame on some sides (no table visible there).
    if rng.random() < 0.5:
        limit = border + int(pad * 0.6)
        t, b, l, r = (rng.randint(0, limit) if rng.random() < 0.5 else 0 for _ in range(4))
        photo = photo[t:photo.shape[0] - b, l:photo.shape[1] - r]

    # Uneven lighting: linear gradient + soft shadow blob.
    ph, pw = photo.shape
    yy, xx = np.mgrid[0:ph, 0:pw]
    angle = rng.uniform(0, 2 * np.pi)
    grad = (np.cos(angle) * xx / pw + np.sin(angle) * yy / ph)
    grad = (grad - grad.min()) / (np.ptp(grad) + 1e-9)
    light = rng.uniform(0.6, 0.8) + grad * rng.uniform(0.2, 0.4)
    cy, cx, r = rng.uniform(0, ph), rng.uniform(0, pw), rng.uniform(0.2, 0.5) * max(ph, pw)
    shadow = 1 - rng.uniform(0.1, 0.3) * np.exp(-((yy - cy) ** 2 + (xx - cx) ** 2) / (2 * r * r))
    photo = photo * light * shadow

    # Camera blur, sensor noise, phone resolution, JPEG.
    img = Image.fromarray(np.clip(photo, 0, 255).astype(np.uint8))
    img = img.filter(ImageFilter.GaussianBlur(rng.uniform(0.8, 2.0)))
    arr = np.asarray(img, dtype=np.float32) + np.random.default_rng(rng.randint(0, 1 << 30)).normal(0, rng.uniform(3, 8), img.size[::-1])
    img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
    img.thumbnail((2000, 2000))
    out = io.BytesIO()
    img.convert("RGB").save(out, format="JPEG", quality=rng.randint(70, 90))
    return out.getvalue()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", default="data/reference_drawings")
    parser.add_argument("--per-class", type=int, default=30)
    parser.add_argument("--seed", type=int, default=0)
    parser.add_argument("--save-examples", default=None, help="folder for before/after examples")
    args = parser.parse_args()

    settings = get_settings()
    model = MobileNetCDTService(settings)
    rng = random.Random(args.seed)

    def prepare(raw: bytes, normalize: bool) -> tuple[bytes, bool]:
        data = compress_scan_image(raw, settings.max_upload_image_side, settings.upload_jpeg_quality)
        return normalize_drawing_bytes(data) if normalize else (data, False)

    conditions = ["scan", "scan+norm", "photo", "photo+norm"]
    correct = {c: 0 for c in conditions}
    applied = {c: 0 for c in conditions}
    per_class = {c: np.zeros((6, 2), int) for c in conditions}
    total = 0
    examples = Path(args.save_examples) if args.save_examples else None
    if examples:
        examples.mkdir(parents=True, exist_ok=True)

    for label in range(6):
        files = sorted((Path(args.data) / str(label)).glob("*.jpg"))
        for path in rng.sample(files, min(args.per_class, len(files))):
            scan_bytes = path.read_bytes()
            photo_bytes = simulate_phone_photo(Image.open(path), rng)
            inputs = {
                "scan": prepare(scan_bytes, False),
                "scan+norm": prepare(scan_bytes, True),
                "photo": prepare(photo_bytes, False),
                "photo+norm": prepare(photo_bytes, True),
            }
            for cond, (data, was_applied) in inputs.items():
                pred = model.predict(data).predicted_class
                correct[cond] += int(pred == label)
                applied[cond] += int(was_applied)
                per_class[cond][label] += (int(pred == label), 1)
            total += 1
            if examples and total % 25 == 1:
                Image.open(io.BytesIO(inputs["photo"][0])).save(examples / f"{label}_{path.stem}_photo.jpg")
                Image.open(io.BytesIO(inputs["photo+norm"][0])).save(examples / f"{label}_{path.stem}_norm.jpg")

    print(f"\nimages per condition: {total}\n")
    print(f"{'condition':<12} {'accuracy':>9} {'normaliser applied':>20}   per-class accuracy (0..5)")
    for cond in conditions:
        pc = " ".join(f"{c / n:5.0%}" for c, n in per_class[cond])
        print(f"{cond:<12} {correct[cond] / total:>9.1%} {applied[cond]:>14}/{total:<5}   {pc}")


if __name__ == "__main__":
    main()
