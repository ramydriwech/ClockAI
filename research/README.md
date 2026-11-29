# Research

Notebooks behind ClockAI's model: data, training, explainability, and the phone-photo study.

| Notebook | What it covers | Where to run it |
|---|---|---|
| [`00_dataset.ipynb`](00_dataset.ipynb) | Class balance, example drawings per score, physical augmentation | CPU, ~30 s |
| [`01_training.ipynb`](01_training.ipynb) | **V1 → V2 → V3** training: DenseNet-121 baseline, DenseNet-121 + ×3 physical augmentation, MobileNetV3-Large (final model) | **GPU** (Kaggle), ~1 h per version |
| [`02_explainability.ipynb`](02_explainability.ipynb) | Grad-CAM vs Grad-CAM++ vs SHAP on the deployed model, visual and quantitative comparison | CPU, ~1 h (SHAP dominates) |
| [`03_photo_domain_gap.ipynb`](03_photo_domain_gap.ipynb) | Why phone photos broke the model, and how the photo normaliser fixes it | CPU, ~10 min |

Figures are written to [`../docs/figures/`](../docs/figures) and metrics to [`results/`](results).

## Data

[Kaggle: `aasdddf/classed-cdt`](https://www.kaggle.com/datasets/aasdddf/classed-cdt). It has 21,600 scanned Clock Drawing Test images (`train/` with 18,540 and `valid/` with 3,060), balanced across six ordinal scores, where **0 = severe impairment** and **5 = cognitively intact**.
The images are not redistributed here.

Local runs read these paths, which you can override with environment variables:

| Variable | Default |
|---|---|
| `CLOCKAI_TRAIN_DIR` | `../CDT_dataset` |
| `CLOCKAI_VALID_DIR` | `../backend/shap_background/valid` (the dataset's `valid/` folder) |

Notebooks 02 and 03 use the full `valid/` folder when it's present. Otherwise they use `../backend/data/reference_drawings`, a balanced sample of 30 drawings per score that ships with the repository and is also the backend's SHAP background set.

## Training on Kaggle

1. Create a new notebook and upload `01_training.ipynb` (*File → Import notebook*).
2. *Add data* → search **classed-cdt** (by `aasdddf`).
3. *Settings → Accelerator* → **GPU T4 / P100**.
4. Set `VERSION = "v3"` (or `"v1"` / `"v2"`) in the first cell, then *Run all*. Dataset paths are detected automatically.
5. Download `outputs/v3/best_model.pth` and copy it to `backend/artifacts/best_model.pth`. The notebook also writes the learning curves, the confusion matrices and `results.json`.

A run interrupted by Kaggle's session limit resumes from `outputs/<version>/last.pt`.
Setting `CLOCKAI_SMOKE=1` runs a one-epoch check on 12 images per class, which is useful before a long GPU run.
