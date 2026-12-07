import os
from datetime import datetime, timezone
from pathlib import Path

import numpy as np
import pandas as pd
from sklearn.metrics import precision_recall_fscore_support

from checker_features import LABELS
from ft_model import FineTunedChecker
from ft_rules import apply_rules


BASE_DIR = Path(__file__).resolve().parent
RESULTS_DIR = BASE_DIR / "results"
LOCKED_TEST_PATH = BASE_DIR / "real_test_LOCKED.csv"
FINE_TUNED_DIR = BASE_DIR / "checker_ft"
MIN_WORDS = 8
BOOTSTRAP_ITERATIONS = 1000


def load_locked_data() -> pd.DataFrame:
    if not LOCKED_TEST_PATH.is_file():
        raise FileNotFoundError(f"Locked test set not found: {LOCKED_TEST_PATH}")
    frame = pd.read_csv(LOCKED_TEST_PATH)
    required = ["text", *LABELS]
    missing = [column for column in required if column not in frame.columns]
    if missing:
        raise ValueError(
            "Locked test set is missing required columns: " + ", ".join(missing)
        )
    if frame[required].isna().any().any():
        raise ValueError("Locked test set contains missing text or label values.")
    if not frame[LABELS].isin([0, 1]).all().all():
        raise ValueError("Locked test labels must be binary values (0 or 1).")
    return frame.reset_index(drop=True)


def f1_scores(actual: np.ndarray, predicted: np.ndarray) -> tuple[np.ndarray, float]:
    label_scores = []
    for index in range(len(LABELS)):
        _, _, f1, _ = precision_recall_fscore_support(
            actual[:, index],
            predicted[:, index],
            average="binary",
            zero_division=0,
        )
        label_scores.append(float(f1))
    return np.asarray(label_scores), float(np.mean(label_scores))


def bootstrap_f1_intervals(
    actual: np.ndarray,
    predicted: np.ndarray,
) -> tuple[list[tuple[float, float]], tuple[float, float]]:
    rng = np.random.default_rng(42)
    label_samples = [[] for _ in LABELS]
    macro_samples = []
    for _ in range(BOOTSTRAP_ITERATIONS):
        indices = rng.integers(0, len(actual), size=len(actual))
        scores, macro = f1_scores(actual[indices], predicted[indices])
        for label_index, score in enumerate(scores):
            label_samples[label_index].append(float(score))
        macro_samples.append(macro)
    label_intervals = [
        tuple(np.percentile(samples, [2.5, 97.5]).tolist())
        for samples in label_samples
    ]
    macro_interval = tuple(np.percentile(macro_samples, [2.5, 97.5]).tolist())
    return label_intervals, macro_interval


def metric_records(actual: np.ndarray, predicted: np.ndarray) -> list[dict]:
    intervals, macro_interval = bootstrap_f1_intervals(actual, predicted)
    records = []
    precisions, recalls, f1s = [], [], []
    for index, label in enumerate(LABELS):
        precision, recall, f1, _ = precision_recall_fscore_support(
            actual[:, index],
            predicted[:, index],
            average="binary",
            zero_division=0,
        )
        precisions.append(float(precision))
        recalls.append(float(recall))
        f1s.append(float(f1))
        records.append(
            {
                "label": label,
                "precision": float(precision),
                "recall": float(recall),
                "f1": float(f1),
                "ci": intervals[index],
                "positives": int(actual[:, index].sum()),
            }
        )
    records.append(
        {
            "label": "macro",
            "precision": float(np.mean(precisions)),
            "recall": float(np.mean(recalls)),
            "f1": float(np.mean(f1s)),
            "ci": macro_interval,
            "positives": int(actual.sum()),
        }
    )
    return records


def main() -> None:
    checker_dir = FINE_TUNED_DIR
    thresholds_path = checker_dir / "thresholds.json"
    if not checker_dir.is_dir() or not thresholds_path.is_file():
        raise FileNotFoundError(
            "Refusing locked evaluation: checker_ft/ and checker_ft/thresholds.json "
            "must exist first."
        )

    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    summary_path = RESULTS_DIR / "locked_summary.md"
    started_path = RESULTS_DIR / "locked_evaluation_started.txt"
    if summary_path.exists() or started_path.exists():
        raise RuntimeError(
            "Locked evaluation is one-time only; a previous run has already started."
        )

    from app import Draft, check

    checker = FineTunedChecker(checker_dir)
    frame = load_locked_data()
    texts = frame["text"].astype(str).tolist()
    actual = frame[LABELS].to_numpy(dtype=int)
    started_path.write_text(
        "Locked evaluation started "
        + datetime.now(timezone.utc).isoformat()
        + "\nDo not rerun or tune on these results.\n",
        encoding="utf-8",
    )

    a_predictions = []
    for text in texts:
        result = check(Draft(text=text))
        a_predictions.append(
            [int(result["criteria"][label] == "ok") for label in LABELS]
        )
    a_predictions = np.asarray(a_predictions, dtype=int)

    b_probabilities = checker.predict_proba(texts)
    b_raw = (b_probabilities >= 0.5).astype(int)
    tuned_model_predictions = checker.predict(texts)
    b_rules_tuned = np.vstack(
        [
            apply_rules(text, prediction, probabilities)
            for text, prediction, probabilities in zip(
                texts,
                tuned_model_predictions,
                b_probabilities,
            )
        ]
    )

    systems = {
        "A (app.check)": a_predictions,
        "B-raw": b_raw,
        "B+rules+tuned": b_rules_tuned,
    }
    sections = [
        f"Scored all {len(frame)} locked rows, matching `evaluate_locked.py`; short entries use the app fallback for A and B+rules+tuned."
    ]
    positive_counts = {label: int(frame[label].sum()) for label in LABELS}
    sections.append(
        "## Positive examples\n\n"
        + "\n".join(f"- {label}: {count}" for label, count in positive_counts.items())
    )
    sections.append(
        f"**Warning:** `learning` has only {positive_counts.get('learning', 0)} positive "
        "examples (about 2); do not use this score to judge learning performance."
    )

    for name, predicted in systems.items():
        records = metric_records(actual, predicted)
        lines = [
            f"## {name}",
            "",
            "| label | precision | recall | F1 | bootstrap 95% CI (F1) | positives |",
            "| --- | ---: | ---: | ---: | --- | ---: |",
        ]
        for record in records:
            low, high = record["ci"]
            lines.append(
                f"| {record['label']} | {record['precision']:.3f} | "
                f"{record['recall']:.3f} | {record['f1']:.3f} | "
                f"[{low:.3f}, {high:.3f}] | {record['positives']} |"
            )
        sections.append("\n".join(lines))

    sections.append(
        "This locked set was evaluated once and must not be used for threshold, "
        "hyperparameter, or model selection."
    )
    temporary_path = summary_path.with_suffix(".md.tmp")
    temporary_path.write_text(
        "# Locked-set comparison\n\n" + "\n\n".join(sections) + "\n",
        encoding="utf-8",
    )
    os.replace(temporary_path, summary_path)
    print("\n".join(sections))
    print(f"\nWrote {summary_path}. Do not tune on these locked-set results.")


if __name__ == "__main__":
    main()
