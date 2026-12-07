import os
from pathlib import Path

import numpy as np
import pandas as pd

from checker_features import (
    LABELS,
    MODEL_NAME,
    combine_hybrid_features,
    encode_learning_prototypes,
    encode_texts,
    load_sentence_encoder,
    make_vectorizer,
)
from compare_cv import apply_rules
from finetune import RESULTS_DIR, fold_splits, get_or_create_folds, load_training_data
from train import REAL_WEIGHT, make_classifier


BASE_DIR = Path(__file__).resolve().parent


def positive_probabilities(classifier, features) -> np.ndarray:
    outputs = classifier.predict_proba(features)
    probabilities = np.zeros((features.shape[0], len(LABELS)), dtype=float)
    for label_index, (estimator, output) in enumerate(
        zip(classifier.estimators_, outputs)
    ):
        positive_indices = np.flatnonzero(np.asarray(estimator.classes_) == 1)
        if len(positive_indices) != 1:
            raise RuntimeError(
                f"The classifier is missing a positive class for {LABELS[label_index]}."
            )
        probabilities[:, label_index] = output[:, positive_indices[0]]
    return probabilities


def save_array(path: Path, values: np.ndarray) -> None:
    temporary_path = path.with_suffix(path.suffix + ".tmp")
    with temporary_path.open("wb") as file:
        np.save(file, values)
    os.replace(temporary_path, path)


def load_saved(path: Path, row_ids: np.ndarray) -> np.ndarray:
    values = np.load(path, allow_pickle=False)
    if values.shape != (len(row_ids), len(LABELS) + 1):
        raise ValueError(f"{path} has an unexpected shape.")
    if not np.array_equal(values[:, 0].astype(np.int64), row_ids):
        raise ValueError(f"{path} contains unexpected development row ids.")
    return values[:, 1:]


def main() -> None:
    synthetic, dev_rows = load_training_data()
    manifest = get_or_create_folds(dev_rows)
    row_ids = manifest["row_index"].to_numpy(dtype=np.int64)
    probability_path = RESULTS_DIR / "a_oof.npy"
    prediction_path = RESULTS_DIR / "a_oof_preds.npy"
    if probability_path.is_file() and prediction_path.is_file():
        load_saved(probability_path, row_ids)
        load_saved(prediction_path, row_ids)
        print("Skipping completed Approach A out-of-fold predictions.")
        return

    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    synthetic_texts = synthetic["text"].astype(str).tolist()
    dev_texts = dev_rows["text"].astype(str).tolist()
    normalized_texts = dev_texts
    folds = fold_splits(dev_rows)

    encoder = None
    prototypes = None
    synthetic_embeddings = None
    dev_embeddings = None
    probabilities = np.full((len(dev_rows), len(LABELS)), np.nan, dtype=float)
    predictions = np.full((len(dev_rows), len(LABELS)), -1, dtype=int)
    for fold_id, (train_indices, validation_indices) in enumerate(folds, start=1):
        validation_row_ids = row_ids[validation_indices]
        fold_probability_path = RESULTS_DIR / f"a_oof_fold{fold_id}.npy"
        fold_prediction_path = RESULTS_DIR / f"a_oof_preds_fold{fold_id}.npy"
        if fold_probability_path.is_file() and fold_prediction_path.is_file():
            probabilities[validation_indices] = load_saved(
                fold_probability_path,
                validation_row_ids,
            )
            predictions[validation_indices] = load_saved(
                fold_prediction_path,
                validation_row_ids,
            ).astype(int)
            print(f"Skipping completed Approach A fold {fold_id}/5.")
            continue

        print(f"Training Approach A fold {fold_id}/5.")
        if encoder is None:
            encoder = load_sentence_encoder(MODEL_NAME)
            prototypes = encode_learning_prototypes(encoder)
            synthetic_embeddings = encode_texts(encoder, synthetic_texts)
            dev_embeddings = encode_texts(encoder, dev_texts)
        fold_real = dev_rows.iloc[train_indices]
        train_texts = synthetic_texts + fold_real["text"].astype(str).tolist()
        train_embeddings = np.vstack(
            (synthetic_embeddings, dev_embeddings[train_indices])
        )
        vectorizer = make_vectorizer()
        train_lexical = vectorizer.fit_transform(train_texts)
        train_features = combine_hybrid_features(
            train_lexical,
            train_embeddings,
            prototypes,
        )

        validation_texts = [normalized_texts[index] for index in validation_indices]
        validation_lexical = vectorizer.transform(validation_texts)
        validation_features = combine_hybrid_features(
            validation_lexical,
            dev_embeddings[validation_indices],
            prototypes,
        )
        train_labels = pd.concat(
            [synthetic[LABELS], fold_real[LABELS]],
            ignore_index=True,
        )
        sample_weights = np.concatenate(
            (
                np.ones(len(synthetic)),
                np.full(len(fold_real), REAL_WEIGHT),
            )
        )
        classifier = make_classifier()
        classifier.fit(
            train_features,
            train_labels,
            sample_weight=sample_weights,
        )
        fold_probabilities = positive_probabilities(classifier, validation_features)
        model_predictions = classifier.predict(validation_features).astype(int)
        fold_predictions = np.vstack(
            [
                apply_rules(text, prediction, probability)
                for text, prediction, probability in zip(
                    validation_texts,
                    model_predictions,
                    fold_probabilities,
                )
            ]
        )
        probabilities[validation_indices] = fold_probabilities
        predictions[validation_indices] = fold_predictions
        save_array(
            fold_probability_path,
            np.column_stack((validation_row_ids, fold_probabilities)),
        )
        save_array(
            fold_prediction_path,
            np.column_stack((validation_row_ids, fold_predictions)),
        )

    if np.isnan(probabilities).any() or np.any(predictions < 0):
        raise RuntimeError("Approach A did not produce OOF results for every dev row.")
    save_array(probability_path, np.column_stack((row_ids, probabilities)))
    save_array(prediction_path, np.column_stack((row_ids, predictions)))
    print(f"Saved Approach A OOF results for {len(row_ids)} rows.")


if __name__ == "__main__":
    main()
