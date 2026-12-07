import argparse
import json
import os
from pathlib import Path

import numpy as np
import pandas as pd
from sklearn.metrics import precision_recall_fscore_support

from checker_features import LABELS
from finetune import (
    DEFAULT_FOLDS,
    RESULTS_DIR,
    get_or_create_folds,
    load_training_data,
)
from ft_rules import apply_rules
from suggestions import normalize_text


BASE_DIR = Path(__file__).resolve().parent
THRESHOLD_GRID = np.round(np.arange(0.2, 0.8001, 0.05), 2)
WHAT_DONE_INDEX = LABELS.index("what_done")
WHAT_DONE_THRESHOLD_GRID = np.round(np.arange(0.2, 0.9001, 0.05), 2)
WHAT_DONE_MIN_PRECISION = 0.96
MALAY_STOPWORDS = {
    "yang",
    "dan",
    "di",
    "untuk",
    "saya",
    "dengan",
    "tidak",
    "ini",
    "itu",
    "kerja",
    "hari",
}


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Compare CV out-of-fold results.")
    parser.add_argument("--seeds", nargs="+", type=int, default=[1, 2, 3])
    parser.add_argument("--epochs", type=int, default=5)
    return parser


def load_oof(path: Path, expected_row_ids: np.ndarray) -> np.ndarray:
    values = np.load(path, allow_pickle=False)
    expected_shape = (len(expected_row_ids), len(LABELS) + 1)
    if values.shape != expected_shape:
        raise ValueError(f"{path} has shape {values.shape}; expected {expected_shape}.")
    if not np.array_equal(values[:, 0].astype(np.int64), expected_row_ids):
        raise ValueError(f"{path} contains unexpected development row ids.")
    probabilities = values[:, 1:]
    if not np.isfinite(probabilities).all() or np.any(
        (probabilities < 0) | (probabilities > 1)
    ):
        raise ValueError(f"{path} contains invalid probabilities or predictions.")
    return probabilities


def predictions_with_rules(
    texts: list[str],
    probabilities: np.ndarray,
    thresholds: np.ndarray,
) -> np.ndarray:
    base = (probabilities >= thresholds[None, :]).astype(int)
    rule_floor, forced_zero = rule_effects(texts, probabilities)
    return apply_rule_effects(base, rule_floor, forced_zero)


def rule_effects(
    texts: list[str],
    probabilities: np.ndarray,
) -> tuple[np.ndarray, np.ndarray]:
    zeros = np.zeros(len(LABELS), dtype=int)
    ones = np.ones(len(LABELS), dtype=int)
    floors = []
    forced_ones = []
    for text, probability in zip(texts, probabilities):
        floors.append(apply_rules(text, zeros, probability))
        forced_ones.append(apply_rules(text, ones, probability))
    forced_zero = np.asarray(forced_ones, dtype=int) == 0
    return np.asarray(floors, dtype=int), forced_zero


def apply_rule_effects(
    predictions: np.ndarray,
    rule_floor: np.ndarray,
    forced_zero: np.ndarray,
) -> np.ndarray:
    return np.where(
        forced_zero,
        0,
        np.maximum(predictions, rule_floor),
    )


def f1_for_label(actual: np.ndarray, predicted: np.ndarray, label_index: int) -> float:
    _, _, score, _ = precision_recall_fscore_support(
        actual[:, label_index],
        predicted[:, label_index],
        average="binary",
        zero_division=0,
    )
    return float(score)


def precision_for_label(
    actual: np.ndarray,
    predicted: np.ndarray,
    label_index: int,
) -> float:
    precision, _, _, _ = precision_recall_fscore_support(
        actual[:, label_index],
        predicted[:, label_index],
        average="binary",
        zero_division=0,
    )
    return float(precision)


def select_thresholds(
    texts: list[str],
    actual: np.ndarray,
    probabilities: np.ndarray,
    mask: np.ndarray,
    selection_context: str = "OOF data",
) -> np.ndarray:
    selected = np.full(len(LABELS), 0.5, dtype=float)
    rule_floor, forced_zero = rule_effects(texts, probabilities)
    for label_index in range(len(LABELS)):
        threshold_grid = (
            WHAT_DONE_THRESHOLD_GRID
            if label_index == WHAT_DONE_INDEX
            else THRESHOLD_GRID
        )
        candidates = []
        for threshold in threshold_grid:
            thresholds = np.full(len(LABELS), 0.5, dtype=float)
            thresholds[label_index] = threshold
            base = (probabilities >= thresholds[None, :]).astype(int)
            predictions = apply_rule_effects(base, rule_floor, forced_zero)
            score = f1_for_label(
                actual[mask],
                predictions[mask],
                label_index,
            )
            if label_index == WHAT_DONE_INDEX:
                precision = precision_for_label(
                    actual[mask],
                    predictions[mask],
                    label_index,
                )
                candidates.append((precision, score, float(threshold)))
            else:
                candidates.append(
                    (score, -abs(float(threshold) - 0.5), float(threshold))
                )

        if label_index == WHAT_DONE_INDEX:
            eligible = [
                (score, -abs(threshold - 0.5), threshold)
                for precision, score, threshold in candidates
                if precision >= WHAT_DONE_MIN_PRECISION
            ]
            if eligible:
                selected[label_index] = max(eligible)[2]
            else:
                precision, _, threshold = max(
                    candidates,
                    key=lambda item: (
                        item[0],
                        item[1],
                        -abs(item[2] - 0.5),
                        item[2],
                    ),
                )
                selected[label_index] = threshold
                print(
                    "Warning: no what_done threshold reaches precision "
                    f"{WHAT_DONE_MIN_PRECISION:.2f} on {selection_context}; "
                    f"selected {threshold:.2f} with highest precision "
                    f"{precision:.3f}."
                )
        else:
            selected[label_index] = max(candidates)[2]
    return selected


def nested_threshold_predictions(
    texts: list[str],
    actual: np.ndarray,
    probabilities: np.ndarray,
    fold_ids: np.ndarray,
    score_mask: np.ndarray,
) -> tuple[np.ndarray, dict[int, np.ndarray]]:
    predictions = np.zeros_like(actual, dtype=int)
    thresholds_by_fold = {}
    for fold_id in range(1, DEFAULT_FOLDS + 1):
        tune_mask = (fold_ids != fold_id) & score_mask
        held_mask = fold_ids == fold_id
        if not tune_mask.any() or not held_mask.any():
            raise ValueError(f"Fold {fold_id} has no tuning or held-out rows.")
        tune_indices = np.flatnonzero(tune_mask)
        thresholds = select_thresholds(
            [texts[index] for index in tune_indices],
            actual[tune_indices],
            probabilities[tune_indices],
            np.ones(len(tune_indices), dtype=bool),
            selection_context=f"OOF rows excluding fold {fold_id}",
        )
        thresholds_by_fold[fold_id] = thresholds
        predictions[held_mask] = predictions_with_rules(
            [texts[index] for index in np.flatnonzero(held_mask)],
            probabilities[held_mask],
            thresholds,
        )
    return predictions, thresholds_by_fold


def metrics_for(
    actual: np.ndarray,
    predicted: np.ndarray,
) -> tuple[list[dict], dict]:
    records = []
    values = []
    for index, label in enumerate(LABELS):
        precision, recall, f1, _ = precision_recall_fscore_support(
            actual[:, index],
            predicted[:, index],
            average="binary",
            zero_division=0,
        )
        positives = int(actual[:, index].sum())
        values.append((float(precision), float(recall), float(f1)))
        records.append(
            {
                "label": label,
                "precision": float(precision),
                "recall": float(recall),
                "f1": float(f1),
                "positives": positives,
            }
        )
    macro = {
        "label": "macro",
        "precision": float(np.mean([value[0] for value in values])),
        "recall": float(np.mean([value[1] for value in values])),
        "f1": float(np.mean([value[2] for value in values])),
        "positives": int(actual.sum()),
    }
    return records, macro


def bootstrap_f1_difference(
    actual: np.ndarray,
    baseline: np.ndarray,
    comparison: np.ndarray,
    label_index: int,
    seed: int = 42,
    iterations: int = 1000,
) -> tuple[float, float, float]:
    rng = np.random.default_rng(seed)
    n = len(actual)
    differences = np.empty(iterations, dtype=float)
    for iteration in range(iterations):
        sample = rng.integers(0, n, size=n)
        differences[iteration] = f1_for_label(
            actual[sample],
            comparison[sample],
            label_index,
        ) - f1_for_label(actual[sample], baseline[sample], label_index)
    low, high = np.percentile(differences, [2.5, 97.5])
    point = f1_for_label(actual, comparison, label_index) - f1_for_label(
        actual,
        baseline,
        label_index,
    )
    return point, float(low), float(high)


def language_groups(texts: list[str]) -> np.ndarray:
    languages = []
    for text in texts:
        tokens = normalize_text(text).lower().split()
        languages.append(
            "Malay"
            if sum(token in MALAY_STOPWORDS for token in tokens) >= 3
            else "English"
        )
    return np.asarray(languages)


def append_metrics(
    rows: list[dict],
    section: str,
    system: str,
    actual: np.ndarray,
    predicted: np.ndarray,
    language: str = "all",
) -> dict:
    label_records, macro = metrics_for(actual, predicted)
    for record in label_records + [macro]:
        rows.append(
            {
                "section": section,
                "system": system,
                "language": language,
                **record,
                "macro_f1": macro["f1"],
            }
        )
    return macro


def write_summary(path: Path, title: str, sections: list[str]) -> None:
    temporary_path = path.with_suffix(path.suffix + ".tmp")
    temporary_path.write_text(title + "\n\n" + "\n\n".join(sections) + "\n", encoding="utf-8")
    os.replace(temporary_path, path)


def markdown_table(headers: list[str], rows: list[list[object]]) -> str:
    lines = [
        "| " + " | ".join(headers) + " |",
        "| " + " | ".join("---" for _ in headers) + " |",
    ]
    lines.extend("| " + " | ".join(str(value) for value in row) + " |" for row in rows)
    return "\n".join(lines)


def main() -> None:
    args = build_parser().parse_args()
    if args.epochs < 1:
        raise ValueError("--epochs must be positive.")
    if not args.seeds:
        raise ValueError("Provide at least one seed.")

    _, dev_rows = load_training_data()
    manifest = get_or_create_folds(dev_rows)
    row_ids = manifest["row_index"].to_numpy(dtype=np.int64)
    fold_ids = manifest["fold"].to_numpy(dtype=int)
    texts = dev_rows["text"].astype(str).tolist()
    actual = dev_rows[LABELS].to_numpy(dtype=int)
    word_counts = np.array([len(normalize_text(text).split()) for text in texts])
    score_mask = word_counts >= 8
    if not score_mask.any():
        raise ValueError("No development rows have at least eight words.")

    a_probabilities = load_oof(RESULTS_DIR / "a_oof.npy", row_ids)
    a_predictions = load_oof(RESULTS_DIR / "a_oof_preds.npy", row_ids).astype(int)
    seed_probabilities = []
    for seed in args.seeds:
        seed_oof = np.full((len(dev_rows), len(LABELS)), np.nan, dtype=float)
        for fold_id in range(1, DEFAULT_FOLDS + 1):
            validation_ids = row_ids[fold_ids == fold_id]
            path = RESULTS_DIR / f"ft_oof_seed{seed}_fold{fold_id}.npy"
            seed_oof[validation_ids] = load_oof(path, validation_ids)
        if np.isnan(seed_oof).any():
            raise RuntimeError(f"Seed {seed} is missing out-of-fold predictions.")
        seed_probabilities.append(seed_oof)
    seed_probabilities_array = np.stack(seed_probabilities)
    mean_probabilities = seed_probabilities_array.mean(axis=0)

    threshold_05 = np.full(len(LABELS), 0.5, dtype=float)
    b_raw = (mean_probabilities >= threshold_05[None, :]).astype(int)
    b_rules = predictions_with_rules(texts, mean_probabilities, threshold_05)
    b_tuned_nested, nested_thresholds = nested_threshold_predictions(
        texts,
        actual,
        mean_probabilities,
        fold_ids,
        score_mask,
    )
    final_thresholds = select_thresholds(
        texts,
        actual,
        mean_probabilities,
        score_mask,
        selection_context="all development OOF rows",
    )

    all_records = []
    fold_metric_rows = []
    for fold_id in range(1, DEFAULT_FOLDS + 1):
        fold_mask = (fold_ids == fold_id) & score_mask
        fold_systems = {
            "A (rules)": a_predictions,
            "B-raw": b_raw,
            "B+rules": b_rules,
            "B+rules+tuned": b_tuned_nested,
        }
        for name, prediction in fold_systems.items():
            fold_macro = append_metrics(
                all_records,
                f"fold_{fold_id}",
                name,
                actual[fold_mask],
                prediction[fold_mask],
            )
            label_records, _ = metrics_for(actual[fold_mask], prediction[fold_mask])
            fold_metric_rows.extend(
                [
                    [
                        fold_id,
                        name,
                        record["label"],
                        f"{record['precision']:.3f}",
                        f"{record['recall']:.3f}",
                        f"{record['f1']:.3f}",
                        record["positives"],
                    ]
                    for record in label_records
                ]
            )
            fold_metric_rows.append(
                [
                    fold_id,
                    name,
                    "macro",
                    "",
                    "",
                    f"{fold_macro['f1']:.3f}",
                    int(actual[fold_mask].sum()),
                ]
            )

    all_records.append(
        {
            "section": "nested_thresholds",
            "system": "B+rules+tuned",
            "language": "all",
            "label": "thresholds",
            "precision": np.nan,
            "recall": np.nan,
            "f1": np.nan,
            "positives": int(actual[score_mask].sum()),
            "macro_f1": np.nan,
            "thresholds": json.dumps(
                {str(fold): values.tolist() for fold, values in nested_thresholds.items()}
            ),
        }
    )
    pooled_systems = {
        "A (rules)": a_predictions,
        "B-raw": b_raw,
        "B+rules": b_rules,
        "B+rules+tuned": b_tuned_nested,
    }
    pooled_rows = []
    for name, prediction in pooled_systems.items():
        macro = append_metrics(
            all_records,
            "pooled",
            name,
            actual[score_mask],
            prediction[score_mask],
        )
        pooled_rows.append([name, f"{macro['f1']:.3f}"])

    language_ids = language_groups(texts)
    language_rows = []
    for language in ("Malay", "English"):
        language_mask = score_mask & (language_ids == language)
        if not language_mask.any():
            continue
        for name, prediction in pooled_systems.items():
            macro = append_metrics(
                all_records,
                "language",
                name,
                actual[language_mask],
                prediction[language_mask],
                language,
            )
            language_rows.append(
                [language, name, int(language_mask.sum()), f"{macro['f1']:.3f}"]
            )

    delta_rows = []
    for label_index, label in enumerate(LABELS):
        point, low, high = bootstrap_f1_difference(
            actual[score_mask],
            a_predictions[score_mask],
            b_tuned_nested[score_mask],
            label_index,
        )
        delta_rows.append([label, f"{point:+.3f}", f"{low:+.3f}", f"{high:+.3f}"])
        all_records.append(
            {
                "section": "bootstrap_delta",
                "system": "B+rules+tuned - A",
                "language": "all",
                "label": label,
                "precision": np.nan,
                "recall": np.nan,
                "f1": point,
                "positives": int(actual[score_mask, label_index].sum()),
                "macro_f1": np.nan,
                "ci_low": low,
                "ci_high": high,
            }
        )

    seed_rows = []
    seed_macro_values = {
        system: [] for system in ("B-raw", "B+rules", "B+rules+tuned")
    }
    for seed_index, seed in enumerate(args.seeds):
        probs = seed_probabilities_array[seed_index]
        raw_predictions = (probs >= threshold_05[None, :]).astype(int)
        rules_predictions = predictions_with_rules(texts, probs, threshold_05)
        tuned_predictions, _ = nested_threshold_predictions(
            texts,
            actual,
            probs,
            fold_ids,
            score_mask,
        )
        for system, prediction in (
            ("B-raw", raw_predictions),
            ("B+rules", rules_predictions),
            ("B+rules+tuned", tuned_predictions),
        ):
            _, macro = metrics_for(actual[score_mask], prediction[score_mask])
            seed_rows.append([seed, system, macro["f1"]])
            seed_macro_values[system].append(macro["f1"])
            all_records.append(
                {
                    "section": "per_seed",
                    "system": system,
                    "language": "all",
                    "label": f"seed_{seed}_macro",
                    "precision": np.nan,
                    "recall": np.nan,
                    "f1": macro["f1"],
                    "positives": int(actual[score_mask].sum()),
                    "macro_f1": macro["f1"],
                }
            )

    seed_summary_rows = []
    for system in ("B-raw", "B+rules", "B+rules+tuned"):
        values = seed_macro_values[system]
        mean = float(np.mean(values))
        standard_deviation = float(np.std(values, ddof=1)) if len(values) > 1 else 0.0
        seed_summary_rows.append(
            [system, f"{mean:.3f}", f"{standard_deviation:.3f}"]
        )
        all_records.append(
            {
                "section": "per_seed_summary",
                "system": system,
                "language": "all",
                "label": "macro",
                "precision": np.nan,
                "recall": np.nan,
                "f1": mean,
                "positives": int(actual[score_mask].sum()),
                "macro_f1": mean,
                "standard_deviation": standard_deviation,
            }
        )

    epoch_rows = []
    for epoch in range(1, args.epochs + 1):
        epoch_seed_probabilities = []
        for seed in args.seeds:
            seed_epoch = np.full((len(dev_rows), len(LABELS)), np.nan, dtype=float)
            for fold_id in range(1, DEFAULT_FOLDS + 1):
                validation_ids = row_ids[fold_ids == fold_id]
                path = RESULTS_DIR / (
                    f"ft_oof_seed{seed}_fold{fold_id}_epoch{epoch}.npy"
                )
                seed_epoch[validation_ids] = load_oof(path, validation_ids)
            if np.isnan(seed_epoch).any():
                raise RuntimeError(
                    f"Seed {seed} is missing epoch {epoch} out-of-fold predictions."
                )
            epoch_seed_probabilities.append(seed_epoch)
        epoch_probabilities = np.mean(epoch_seed_probabilities, axis=0)
        raw_predictions = (epoch_probabilities >= threshold_05[None, :]).astype(int)
        rules_predictions = predictions_with_rules(texts, epoch_probabilities, threshold_05)
        for system, prediction in (
            ("B-raw", raw_predictions),
            ("B+rules", rules_predictions),
        ):
            _, macro = metrics_for(actual[score_mask], prediction[score_mask])
            epoch_rows.append([epoch, system, f"{macro['f1']:.3f}"])
            all_records.append(
                {
                    "section": "epoch",
                    "system": system,
                    "language": "all",
                    "label": f"epoch_{epoch}_macro",
                    "precision": np.nan,
                    "recall": np.nan,
                    "f1": macro["f1"],
                    "positives": int(actual[score_mask].sum()),
                    "macro_f1": macro["f1"],
                }
            )

    threshold_path = BASE_DIR / "checker_ft" / "thresholds.json"
    if (BASE_DIR / "checker_ft" / "config.json").is_file():
        threshold_path.parent.mkdir(parents=True, exist_ok=True)
        temporary_path = threshold_path.with_suffix(".json.tmp")
        temporary_path.write_text(
            json.dumps(
                {
                    "label_order": LABELS,
                    "thresholds": final_thresholds.tolist(),
                    "selection": "all development OOF data; do not tune on locked test",
                },
                indent=2,
            )
            + "\n",
            encoding="utf-8",
        )
        os.replace(temporary_path, threshold_path)
        print(f"Saved final thresholds to {threshold_path}")
    else:
        print("checker_ft/ is not present yet; final thresholds were not written.")

    output_dir = RESULTS_DIR
    output_dir.mkdir(parents=True, exist_ok=True)
    csv_path = output_dir / "cv_summary.csv"
    pd.DataFrame(all_records).to_csv(csv_path, index=False)
    sections = [
        f"Scored {int(score_mask.sum())}/{len(dev_rows)} development rows (entries under 8 words excluded).",
        "## Pooled macro-F1\n\n"
        + markdown_table(["system", "macro-F1"], pooled_rows),
        "## Per-fold metrics\n\n"
        + markdown_table(
            ["fold", "system", "label", "precision", "recall", "F1", "positives"],
            fold_metric_rows,
        ),
        "## Pooled per-label metrics\n\n"
        + markdown_table(
            ["system", "label", "precision", "recall", "F1", "positives"],
            [
                [
                    record["system"],
                    record["label"],
                    f"{record['precision']:.3f}" if pd.notna(record["precision"]) else "",
                    f"{record['recall']:.3f}" if pd.notna(record["recall"]) else "",
                    f"{record['f1']:.3f}" if pd.notna(record["f1"]) else "",
                    record["positives"],
                ]
                for record in all_records
                if record["section"] == "pooled"
            ],
        ),
        "## Per-seed B macro-F1\n\n"
        + markdown_table(
            ["seed", "system", "macro-F1"],
            [[seed, system, f"{score:.3f}"] for seed, system, score in seed_rows],
        )
        + "\n\nMean ± SD:\n\n"
        + markdown_table(["system", "mean", "SD"], seed_summary_rows),
        "## Epoch comparison\n\n"
        + markdown_table(["epoch", "system", "macro-F1"], epoch_rows),
        "## Nested thresholded B minus A: bootstrap 95% CI for F1 difference\n\n"
        + markdown_table(["label", "difference", "95% CI low", "95% CI high"], delta_rows),
        "## Per-language breakdown\n\n"
        + markdown_table(["language", "system", "rows", "macro-F1"], language_rows)
        + "\n\nPositive counts by language and label:\n\n"
        + markdown_table(
            ["language", "label", "positives"],
            [
                [language, label, int(actual[score_mask & (language_ids == language), idx].sum())]
                for language in ("Malay", "English")
                for idx, label in enumerate(LABELS)
                if np.any(score_mask & (language_ids == language))
            ],
        ),
        "Threshold tuning used only other CV folds' OOF rows for each held-out fold. "
        "Final thresholds, when written, use development OOF data only. Do not tune "
        "on the locked test set.",
    ]
    write_summary(
        output_dir / "cv_summary.md",
        "# Grouped cross-validation comparison",
        sections,
    )
    print(f"Wrote {output_dir / 'cv_summary.md'} and {csv_path}")


if __name__ == "__main__":
    main()
