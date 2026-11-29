<div align="center">

# ClockAI

**Automated Alzheimer's screening from the Clock Drawing Test, with explainable AI and a clinical mobile app**

[![Python](https://img.shields.io/badge/Python-3.11+-3776AB?logo=python&logoColor=white)](https://www.python.org/)
[![PyTorch](https://img.shields.io/badge/PyTorch-MobileNetV3-EE4C2C?logo=pytorch&logoColor=white)](https://pytorch.org/)
[![SHAP](https://img.shields.io/badge/XAI-SHAP-0E2A5C)](https://github.com/shap/shap)
[![FastAPI](https://img.shields.io/badge/FastAPI-backend-009688?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com/)
[![Flutter](https://img.shields.io/badge/Flutter-app-02569B?logo=flutter&logoColor=white)](https://flutter.dev/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

<img src="docs/screenshots/showcase.png" alt="ClockAI app screens" width="100%">

[**Demo**](#demo) · [**Results**](#3-model-training-v1--v2--v3) · [**Explainability**](#4-explainability-why-this-score) · [**Run it**](#quick-start) · [Report (PDF)](docs/ClockAI_Report.pdf) · [Slides (PDF)](docs/ClockAI_Presentation.pdf)

</div>

> [!IMPORTANT]
> ClockAI is an academic research prototype. It is **not a medical device** and must not be used for diagnosis. It is meant to support clinicians, never to replace them.

---

## Overview

The **Clock Drawing Test (CDT)** is a fast, cheap, non-invasive screening test for cognitive impairment: the patient draws a clock showing *11:10*. Scoring it by hand is subjective, varies between raters and is slow at scale.

ClockAI is an end-to-end research project, from dataset to deployed app, that asks one question:

> *Can AI score the Clock Drawing Test automatically while remaining clinically interpretable?*

The project has three parts:

| | Part | What it does |
|---|---|---|
| 🧠 | **AI model** | MobileNetV3-Large classifies a drawing into **6 CDT scores** (0 = severe impairment … 5 = cognitively intact) |
| 🔍 | **Explainability** | **SHAP** shows *which strokes* drove each score: red supports the score, blue argues against it |
| 📱 | **Clinical app** | Flutter + FastAPI platform: photograph a drawing, get a score and an explanation, and have a doctor approve or correct it |

**Key results**

| | |
|---|---|
| **92.24 %** overall accuracy · **0.922** macro F1 | 6-class CDT scoring with MobileNetV3-Large ([report](docs/ClockAI_Report.pdf)) |
| **+23.6 pts** | from the DenseNet-121 baseline (V1) to the final model (V3) |
| **4.2 M** parameters | 40 % fewer than DenseNet-121, small enough for mobile inference |
| **2.3×** | SHAP puts 2.3× more attribution on the pen strokes than chance; Grad-CAM manages 1.06× ([§4](#4-explainability-why-this-score)) |
| **20 % → 92.5 %** | accuracy on phone photos after the domain-gap fix ([§5](#5-discovery-the-phone-photo-domain-gap)) |

## Demo

<div align="center">
<img src="docs/demo/clockai-demo.gif" alt="ClockAI demo" width="340">

<sub>A doctor screens a normal clock (approved), then an impaired one the AI over-scores, which the doctor corrects.
<a href="docs/demo/clockai-demo.mp4">Full-resolution video (MP4)</a></sub>
</div>

Run the whole system yourself with **one command**; see [Quick start](#quick-start).

---

## 1. The problem

Alzheimer's disease is the leading cause of dementia and affects more than 55 million people worldwide. Early detection lets patients get care sooner, but screening is hard to scale. Manual CDT scoring has four weaknesses:

- **Subjective:** scoring systems such as Shulman's leave room for interpretation.
- **Inconsistent:** two raters can score the same drawing differently.
- **Slow at scale:** every drawing needs an expert's time.
- **Unavailable** where specialists are scarce.

An automatic scorer helps only if clinicians can trust it, so **explainability is a requirement, not an add-on.**

## 2. Dataset

[**`classed_CDT`**](https://www.kaggle.com/datasets/aasdddf/classed-cdt) on Kaggle has **21,600 scanned clock drawings** (18,540 in `train/` and 3,060 in `valid/`), balanced at **3,600 per score**.

| Score | 0 | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|---|
| Meaning | severe | marked | moderate | mild | near normal | intact |

<img src="docs/figures/dataset_samples.png" alt="Example drawings per score" width="100%">

Every image is resized to 224×224, converted to 3-channel grayscale and normalised with ImageNet statistics. From V2 on, each original is **replicated three times with its own random physical transform** (rotation ±5°, translation 5 %, scale 0.95–1.05), giving **64,800 images**:

<img src="docs/figures/augmentation.png" alt="Physical augmentation" width="80%">

→ [`research/00_dataset.ipynb`](research/00_dataset.ipynb)

## 3. Model training: V1 → V2 → V3

Three experiments, each fixing the previous one's main weakness:

| Version | Backbone | Data & split | Trainable params | Epochs | Test accuracy | Macro F1 |
|---|---|---|---|---|---|---|
| V1 | DenseNet-121 | 18,540 images, 80/20 split + 3,060-image test folder | 2.17 M / 6.96 M | 20 | 68.63 % | 0.686 |
| V2 | DenseNet-121 + dropout 0.5 | 64,800 augmented images, 75/15/10 split | 2.17 M (31 %) | 10 | 90.00 % | 0.899 |
| **V3** | **MobileNetV3-Large** | same as V2 | **2.99 M / 4.21 M (71 %)** | 20 | **92.24 %** | **0.922** |

<sub>Results as reported in the project report. All models use ImageNet-pretrained backbones with a custom 6-class head and selective layer freezing.</sub>

**V1 overfits:** validation loss rises after epoch 5 while training loss keeps falling. **V2** fixes it with physical augmentation (×3) and stronger dropout, and the curves converge:

| V1: DenseNet-121 baseline | V2: + physical augmentation |
|---|---|
| <img src="docs/figures/report_v1_curves.png" alt="V1 learning curves"> | <img src="docs/figures/report_v2_curves.png" alt="V2 learning curves"> |

**V3 (final model)** switches to **MobileNetV3-Large**. Its depthwise-separable convolutions, squeeze-and-excitation attention and Hard-Swish activations give higher accuracy with 40 % fewer parameters.

| Setting | Value |
|---|---|
| Classifier head | Linear(960→1280) → Hardswish → Dropout(0.2) → Linear(1280→6) |
| Frozen | feature blocks 0–13 (1.22 M params) |
| Optimiser | Adam (β = 0.9, 0.999), lr 5·10⁻⁴, weight decay 10⁻⁴, batch 64 |
| Training | cross-entropy, mixed precision (AMP), dual early stopping (val loss + val accuracy, patience 4), epoch checkpointing |

<img src="docs/figures/v3_confusion_matrix.png" alt="V3 confusion matrix" width="100%">

<sub>The deployed model (`backend/artifacts/best_model.pth`) re-evaluated on a 6,480-image test split built with the training protocol above. Its 92.48 % accuracy and 0.925 macro F1 match the reported figures.</sub>

Almost every error is between **neighbouring scores**, mostly 4 ↔ 5, where the drawings differ only subtly. There are **no long-range errors**: a severe drawing is never scored as intact. The model has learned the ordinal structure of the scale.

→ [`research/01_training.ipynb`](research/01_training.ipynb) runs all three versions with a `VERSION` switch. It runs on Kaggle's free GPU; see [research/README.md](research/README.md).

## 4. Explainability: *why this score?*

Three methods were compared on the deployed model:

| Method | How it explains | Resolution | Sign |
|---|---|---|---|
| Grad-CAM | gradient-weighted activations of the last conv block | 7×7, upsampled | + only |
| Grad-CAM++ | pixel-wise weighting of positive gradients | 7×7, upsampled | + only |
| **SHAP** (expected gradients) | Shapley-value attribution of the score to every pixel | **224×224** | **signed** |

<img src="docs/figures/xai_comparison.png" alt="Grad-CAM vs Grad-CAM++ vs SHAP" width="100%">

On 60 test drawings, where the ink covers only 16 % of the image:

| | Attribution on the drawn strokes | vs. uniform | Attribution in the image centre |
|---|---|---|---|
| Grad-CAM | 16.7 % | 1.06× | 14.7 % |
| Grad-CAM++ | 17.5 % | 1.14× | **23.8 %** (centre-biased) |
| **SHAP** | **36.8 %** | **2.32×** | 15.6 % |

<img src="docs/figures/xai_metrics.png" alt="Quantitative comparison" width="100%">

SHAP follows the pen strokes (hands, digits, the hub), while the CAM methods produce coarse blobs. Grad-CAM++ is concentrated but drawn to the clock's centre. SHAP is also **signed**, so a clinician sees both the evidence *for* a score and the evidence *against* it:

<img src="docs/figures/shap_detail.png" alt="Signed SHAP attribution" width="100%">

That's why **SHAP is the method in the app**. Each result shows the SHAP overlay together with a plain-language summary, for example *"The evidence is concentrated around the centre and hands (26 % of the attribution); 78 % of it supports the predicted score."*

→ [`research/02_explainability.ipynb`](research/02_explainability.ipynb)

## 5. Discovery: the phone-photo domain gap

While testing the app, we noticed that **photos taken with the phone camera were almost always scored 0 (severe)**, even photos of perfect clocks.

The model was trained on clean scans: black ink on white, tightly cropped. A phone photo looks different, with off-white paper, uneven lighting, shadows, the table around the sheet and wide margins. On simulated phone photos the deployed model drops from **93.3 % to 20.0 %**.

**The fix needs no retraining.** The backend turns every photo into a scan-like image before inference ([`drawing_normalizer.py`](backend/app/utils/drawing_normalizer.py)), in five steps:

1. **Flat-field correction:** estimate the paper's brightness and divide it out, which removes shadows and lighting gradients.
2. **Sheet detection:** if the paper is visible on a darker surface, keep only the ink inside the sheet.
3. **Ink segmentation:** Otsu thresholding, then remove specks and anything touching the photo border.
4. **Tight crop** around the drawing, like the training scans.
5. **Pass-through:** images that already look like scans are left untouched.

<img src="docs/figures/photo_normalization.png" alt="Photo normalisation before/after" width="85%">

| Input | Accuracy |
|---|---|
| Training-style scans | 93.3 % |
| Scans + normaliser | 93.3 % (left untouched) |
| **Phone photos** | **20.0 %** |
| **Phone photos + normaliser** | **92.5 %** |

<sub>120 test drawings rendered as realistic simulated phone photos: paper tint, rotation, lighting gradient, shadow, blur, noise and JPEG compression. Half of them also have the sheet cut off by the frame.</sub>

→ [`research/03_photo_domain_gap.ipynb`](research/03_photo_domain_gap.ipynb)

## 6. The app

<table>
<tr>
<td align="center" width="25%"><img src="docs/screenshots/login.png" alt="Login"><br><sub>Sign in · role-based accounts</sub></td>
<td align="center" width="25%"><img src="docs/screenshots/analysis.png" alt="Analysis"><br><sub>Analysis in progress</sub></td>
<td align="center" width="25%"><img src="docs/screenshots/explanation.png" alt="Explanation"><br><sub>Probabilities + explanation</sub></td>
<td align="center" width="25%"><img src="docs/screenshots/corrected.png" alt="Corrected"><br><sub>Clinician correction</sub></td>
</tr>
<tr>
<td align="center"><img src="docs/screenshots/result.png" alt="Result"><br><sub>CDT score gauge</sub></td>
<td align="center"><img src="docs/screenshots/shap-attention.png" alt="SHAP"><br><sub>AI attention (SHAP)</sub></td>
<td align="center"><img src="docs/screenshots/dark-home.png" alt="Dark home"><br><sub>Dark mode</sub></td>
<td align="center"><img src="docs/screenshots/dark-result.png" alt="Dark result"><br><sub>Dark mode</sub></td>
</tr>
</table>

**Roles**

| Role | Can |
|---|---|
| Patient / regular user | upload drawings · see scores and explanations · personal history · share a scan with the team |
| Doctor | everything above · **approve or correct** AI scores with a written justification · access the shared team database |
| Administrator | everything above · see every scan · **approve model updates** |

**Continuous improvement loop:** every clinician correction is stored as a labelled example. When enough corrections have accumulated (`RL_REJECTION_THRESHOLD`), administrators are asked to approve a model update. Once approved, the model is **fine-tuned on the corrected labels** in the background while the current model keeps serving, and the previous version is archived.

## 7. Architecture

```mermaid
flowchart LR
    subgraph App["📱 Flutter app"]
        UI["Screens<br/>GoRouter · Riverpod"] --> API_C["Dio client<br/>JWT in secure storage"]
    end
    subgraph Backend["⚙️ FastAPI backend"]
        AUTH["Auth & roles<br/>JWT · bcrypt"]
        SCAN["Scan service"]
        NORM["Photo normaliser"]
        MODEL["MobileNetV3-Large<br/>PyTorch"]
        XAI["SHAP explainer"]
        LOOP["Feedback-driven<br/>fine-tuning"]
        SCAN --> NORM --> MODEL --> XAI
        SCAN --> LOOP --> MODEL
    end
    DB[("MongoDB<br/>private · main · shared<br/>rejections · updates")]
    ST[("Image storage<br/>S3 or local")]
    API_C -- HTTPS / REST --> AUTH
    API_C --> SCAN
    SCAN --> DB
    SCAN --> ST
```

```mermaid
sequenceDiagram
    actor D as Doctor
    participant A as Flutter app
    participant B as FastAPI
    participant M as MobileNetV3 + SHAP
    participant DB as MongoDB
    D->>A: Photograph / upload a drawing
    A->>B: POST /scan/upload (JWT)
    B->>B: Normalise photo → scan-like image
    B->>M: Predict score + explain (SHAP)
    M-->>B: score, probabilities, signed attribution map
    B->>DB: Store scan (private + main collections)
    B-->>A: Result + overlay + explanation
    D->>A: Approve, or correct with justification
    A->>B: POST /scan/{id}/feedback
    B->>DB: Save review (corrections feed the next model update)
```

**Technology stack**

| Layer | Technologies |
|---|---|
| Machine learning | PyTorch, torchvision (MobileNetV3-Large, DenseNet-121), scikit-learn |
| Explainability | SHAP (GradientExplainer), Grad-CAM, Grad-CAM++ |
| Image processing | NumPy, SciPy, Pillow |
| Backend | FastAPI, Pydantic, Motor (async MongoDB), python-jose (JWT), passlib/bcrypt, boto3 (S3) |
| Mobile app | Flutter, Riverpod, GoRouter, Dio, camera, image_picker, flutter_secure_storage |
| Tooling | Docker / Docker Compose, Kaggle GPUs, Jupyter |

<details>
<summary><b>REST API</b> (interactive docs at <code>/docs</code>)</summary>

| Method | Endpoint | Role | Purpose |
|---|---|---|---|
| POST | `/auth/signup` · `/auth/login` | public | create an account · get a JWT |
| POST | `/scan/upload` | any | score a drawing and explain it |
| GET | `/scan/{id}` | owner / doctor / admin | scan details |
| POST | `/scan/{id}/feedback` | doctor, admin | approve, or reject with the correct score |
| POST | `/scan/{id}/correction` | doctor, admin | edit a correction |
| GET | `/history` | any | role-aware history |
| GET | `/doctors-db` · POST `/doctors-db/share` | doctor, admin · any | team database |
| GET | `/model-updates/status` | any | model update status |
| POST | `/model-updates/{id}/approve` · `/reject` | admin | approve or reject a fine-tuning run |
| GET | `/notifications` | any | notifications |

</details>

## Quick start

### One command (demo mode)

You need **Python 3.11+** and **[Flutter](https://docs.flutter.dev/get-started/install)**. No database, cloud account or secrets are required.

```powershell
# Windows
powershell -ExecutionPolicy Bypass -File demo\run_demo.ps1
```

```bash
# macOS / Linux / Git Bash
bash demo/run_demo.sh
```

The script:

1. installs the backend on the first run (CPU-only PyTorch, a few minutes);
2. starts the API on <http://localhost:8000> with an in-memory database and the bundled model;
3. launches the app on a running **Android emulator**, or in **Chrome** if there isn't one.

Quitting the app stops everything. Add `-Target chrome|android|backend` (Windows) or `chrome|android|backend` (bash) to choose a target. Without Flutter, the script runs the API only.

| Demo account | Email | Password |
|---|---|---|
| Doctor | `doctor@clockai.demo` | `Demo1234` |
| Patient | `user@clockai.demo` | `Demo1234` |
| Admin | `admin@clockai.demo` | `Demo1234` |

On the login screen these accounts are one tap away. Sample drawings are in [`demo/sample_drawings/`](demo/sample_drawings). An API-only walkthrough of every role is also available: `python demo/walkthrough.py`.

<details>
<summary><b>Full setup</b> (MongoDB, your own configuration)</summary>

```bash
cd backend
cp .env.example .env          # set JWT_SECRET_KEY, MONGO_URI, optional S3 credentials
docker compose up --build     # MongoDB + API on :8000
```

Then run the app against it:

```bash
cd mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000     # Android emulator
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8000
```

See [backend/README.md](backend/README.md) and [mobile/README.md](mobile/README.md) for configuration details.

</details>

## Repository structure

```
ClockAI/
├── backend/                 FastAPI service
│   ├── app/                 API routes, services (model, SHAP, normaliser, fine-tuning), schemas
│   ├── artifacts/           deployed model weights (best_model.pth, 17 MB)
│   ├── data/                180 reference drawings (SHAP background set)
│   └── scripts/             evaluation utilities
├── mobile/                  Flutter app (Android · iOS · web)
├── research/                notebooks: dataset · training V1–V3 · explainability · photo domain gap
├── demo/                    one-command launcher, sample drawings, API walkthrough
└── docs/                    report & slides (PDF), figures, screenshots, demo video
```

## Limitations and future work

- **Neighbouring-score confusion (mostly 4 ↔ 5)** is the main source of error. An ordinal loss (CORN), focal loss or a Vision Transformer could help.
- **Evaluation protocol:** augmentation is applied before splitting (§2), so augmented copies of the same drawing can appear in both the training and test sets. A split by original drawing would give a stricter estimate.
- **Phone photos:** the normaliser was validated on simulated photos. Real photos add perspective distortion, glare, ruled paper and pencil strokes, and the app's correction loop is the natural way to collect such data.
- **SHAP latency:** an explanation takes about 7–15 s on a laptop CPU. A GPU, caching or a lighter explainer would make results near-instant.
- **Not built yet:** Firebase image import and a dedicated Celery + Redis worker queue (fine-tuning currently runs as a FastAPI background task).

## Team

Academic project at **SUP'COM** (École Supérieure des Communications de Tunis).

- **Mustapha Rekik**
- **Rami Driouech**

Supervised by **Amel BEN AZZA**.

The clock drawings come from the Kaggle dataset [`classed_CDT`](https://www.kaggle.com/datasets/aasdddf/classed-cdt) by *aasdddf*.

## Citation

```bibtex
@misc{rekik_driouech_2026_clockai,
  title  = {ClockAI: Automated Alzheimer's Screening via the Clock Drawing Test with Explainable AI},
  author = {Rekik, Mustapha and Driouech, Rami},
  year   = {2026},
  note   = {Academic project, SUP'COM. Supervised by Amel Ben Azza},
  howpublished = {\url{https://github.com/ramydriwech/ClockAI}}
}
```

## License

The **source code** is released under the [MIT License](LICENSE).

The **clock drawings** come from the public Kaggle dataset [`classed_CDT`](https://www.kaggle.com/datasets/aasdddf/classed-cdt) by *aasdddf* and are not covered by the MIT License. This repository includes only a small sample (186 images) for the demo and the SHAP background set. Download the full dataset from Kaggle.
