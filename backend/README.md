# ClockAI Backend (FastAPI + Motor + PyTorch)

Clinical backend for ClockAI (Clock Drawing Test AI Assistant) used by neurologists, geriatricians, and psychiatrists.

**Score scale:** model classes are CDT scores: `0` = severe impairment … `5` = cognitively intact. No conversion is applied anywhere.

## Core Capabilities

- JWT authentication (`/auth/signup`, `/auth/login`)
- CDT image upload and inference (`/scan/upload`): returns the score, confidence, all six class probabilities (`model_probabilities`), a SHAP explanation and an overlay image
- Phone-photo normalisation before inference (`app/utils/drawing_normalizer.py`, setting `NORMALIZE_PHOTO_UPLOADS`), recorded per scan as `photo_normalized`
- Scan detail retrieval (`/scan/{scan_id}`)
- SHAP explainability: signed attribution overlay + plain-language summary
- Doctor feedback (`/scan/{scan_id}/feedback`) with approval/rejection
- Correction capture (`/scan/{scan_id}/correction`)
- Role-aware history (`/history`, `/scan/{scan_id}`)
- Shared doctors database (`/doctors-db`, `/doctors-db/share`)
- Model update approvals and notifications (`/model-updates/*`, `/notifications`)

## Data Collections

### `private_scans`

- `scan_id`
- `image_url`
- `owner_id`
- `owner_role`
- `model_predicted_class` (0-5)
- `model_confidence`
- `model_probabilities` (6 floats)
- `shap_interpretation`
- `status` (`approved` or `rejected`)
- `doctor_reviewed` (`false` until a doctor approves or corrects)
- `photo_normalized`
- `created_at`

### `main_scans`

- `scan_id`
- `image_url`
- `owner_id`
- `owner_role`
- `model_predicted_class` (0-5)
- `model_confidence`
- `shap_interpretation`
- `status` (`approved` or `rejected`)
- `created_at`

### `shared_scans`

- `scan_id`
- `shared_by`
- `image_url`
- `model_predicted_class` (0-5)
- `model_confidence`
- `status` (`approved` or `rejected`)
- `created_at`

### `rejections`

- `rejection_id`
- `scan_id`
- `model_predicted_class`
- `doctor_correct_class` (0-5)
- `reason`
- `doctor_id`
- `created_at`
- `used_for_rl` (default `false`)

### `model_update_requests`

- `request_id`
- `status` (`pending`, `approved`, `running`, `completed`, `rejected`)
- `pending_count`
- `created_at`
- `approved_at`

### `notifications`

- `notification_id`
- `audience` (`all`, `admin`, `doctor`, `regular`)
- `title`
- `message`
- `created_at`

## Model Notes

The model service implements a MobileNetV3-Large ImageNet backbone with a custom 6-class head and partial freezing of feature blocks 14-16 plus classifier trainability. It supports:

- `checkpoint_last.pth` full-state restore
- `best_model.pth` weight restore
- `_orig_mod.` key cleanup for `torch.compile` artifacts
- optional `torch.compile(mode="reduce-overhead")`

## SHAP

`ShapService` runs `shap.GradientExplainer` (expected gradients) for the **predicted class only** (`ranked_outputs=1`), against a balanced background set of reference drawings (`data/reference_drawings`, 30 per score). It returns:

- a machine-readable interpretation: `summary`, `focus_label` (e.g. *"10–11 o'clock"*), `support_ratio` (share of attribution that supports the score), and `region_scores` (share of attribution per cell of a 3×3 grid);
- a signed overlay PNG: red supports the score, blue argues against it.

A typical explanation takes 7–15 s on a laptop CPU.

## Scripts

- `python -m scripts.eval_photo_normalization`: accuracy on scans vs simulated phone photos, with and without the normaliser.

## Feedback-driven fine-tuning

On each rejection:

1. rejection is persisted with `used_for_rl=false`
2. count of unused rejections is evaluated
3. if count >= `RL_REJECTION_THRESHOLD` (default: `1000`), a model update request is created
4. administrators approve or reject the request
5. once approved, a background retraining job starts
6. model is fine-tuned on corrected labels and the old model is stored in history
7. processed rejection rows are marked `used_for_rl=true`

## Local Run

For a zero-configuration demo (in-memory database, demo accounts), use `demo/run_demo.ps1` or `demo/run_demo.sh` from the repository root.

1. Create environment and install:

```bash
python -m venv .venv
. .venv/Scripts/activate          # Windows; use . .venv/bin/activate on macOS/Linux
pip install torch torchvision --index-url https://download.pytorch.org/whl/cpu
pip install -r requirements.txt
```

2. Configure environment:

```bash
copy .env.example .env
```

3. Start API:

```bash
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

4. Open docs:

- `http://127.0.0.1:8000/docs`

## Docker

```bash
docker compose up --build
```

This boots MongoDB + API. Provide `backend/.env` before running.

## Storage

- If S3 credentials are configured: uploads use S3
- If S3 is not configured: files are stored in `backend/local_storage` and served at `/static/*`
