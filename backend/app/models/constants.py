SCORE_MAX = 5

CLINICAL_MEANINGS: dict[int, str] = {
    0: "Severe impairment. Profound CDT abnormalities.",
    1: "Marked impairment. Severe planning and spatial errors.",
    2: "Moderate impairment. Significant organizational deficits.",
    3: "Mild impairment. Subtle executive dysfunction likely.",
    4: "Near normal. Minor visuospatial or planning errors.",
    5: "Normal clock drawing. No clear cognitive impairment.",
}

CLINICAL_BANDS: list[tuple[tuple[int, int], str]] = [
    ((0, 1), "0-1: Severe cognitive impairment"),
    ((2, 3), "2-3: Mild to moderate cognitive impairment"),
    ((4, 5), "4-5: Normal to very mild concern"),
]


def to_clinical_score(model_score: int) -> int:
    """Map a model class index to the clinical CDT score.

    The dataset (Kaggle "classed-cdt") and the model share the same ordinal
    scale: class 0 = severe impairment ... class 5 = cognitively intact.
    The class index is therefore the clinical score; we only clamp it.
    """
    return max(0, min(SCORE_MAX, model_score))


def get_clinical_meaning(score: int) -> str:
    clinical_score = to_clinical_score(score)
    return CLINICAL_MEANINGS.get(clinical_score, "Clinical meaning unavailable")


def get_clinical_band(score: int) -> str:
    clinical_score = to_clinical_score(score)
    for score_range, label in CLINICAL_BANDS:
        if score_range[0] <= clinical_score <= score_range[1]:
            return label
    return "Band unavailable"
