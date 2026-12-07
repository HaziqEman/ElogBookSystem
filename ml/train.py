import os
from pathlib import Path

import joblib
import numpy as np
import pandas as pd
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import classification_report
from sklearn.model_selection import KFold
from sklearn.multioutput import MultiOutputClassifier

from checker_features import (
    LABELS,
    LEARNING_INDEX,
    MODEL_NAME,
    FORMAT_VERSION,
    OUTCOME_INDEX,
    TOOLS_INDEX,
    combine_hybrid_features,
    encode_learning_prototypes,
    encode_texts,
    learning_rule,
    load_sentence_encoder,
    make_vectorizer,
    outcome_rule,
)
from suggestions import extract_tools_and_topics

BASE_DIR = Path(__file__).resolve().parent
LOCKED_TEST_PATH = BASE_DIR / "real_test_LOCKED.csv"
HARD_CASES_PATH = BASE_DIR / "hard_cases.csv"
OUTPUT_PATH = BASE_DIR / "checker_hybrid.joblib"
REAL_WEIGHT = 10


def find_real_data_path() -> Path:
    configured_path = os.environ.get("REAL_ENTRIES_FILE")
    candidates = (
        [Path(configured_path)]
        if configured_path
        else [
            BASE_DIR / "real_entries_clean_updated_7-v2.csv",
            BASE_DIR / "real_entries_clean.csv",
        ]
    )
    for candidate in candidates:
        if not candidate.is_absolute():
            candidate = BASE_DIR / candidate
        if candidate.is_file():
            return candidate
    expected = ", ".join(str(path) for path in candidates)
    raise FileNotFoundError(f"Real training data not found. Checked: {expected}")


def make_classifier() -> MultiOutputClassifier:
    return MultiOutputClassifier(
        LogisticRegression(max_iter=1000, class_weight="balanced")
    )


def main() -> None:
    if not LOCKED_TEST_PATH.is_file():
        raise FileNotFoundError(
            f"Locked test set is required and will not be regenerated: {LOCKED_TEST_PATH}"
        )

    labels = LABELS
    real_path = find_real_data_path()
    syn = pd.read_csv(BASE_DIR / "entries.csv", usecols=["text", *labels])
    real = pd.read_csv(real_path, usecols=["text", *labels])
    hard_cases = pd.read_csv(HARD_CASES_PATH, usecols=["text", *labels])
    locked_test = pd.read_csv(LOCKED_TEST_PATH, usecols=["text"]).dropna(subset=["text"])

    syn = syn.dropna(subset=["text"]).reset_index(drop=True)
    real = real.dropna(subset=["text"]).reset_index(drop=True)
    hard_cases = hard_cases.dropna(subset=["text"]).reset_index(drop=True)
    syn[labels] = syn[labels].astype(int)
    real[labels] = real[labels].astype(int)
    hard_cases[labels] = hard_cases[labels].astype(int)

    test_texts = set(locked_test["text"].astype(str))
    real_and_hard_cases = pd.concat([real, hard_cases], ignore_index=True)
    real_and_hard_cases = real_and_hard_cases.drop_duplicates(
        subset=["text"], keep="last"
    )
    real_dev = real_and_hard_cases[
        ~real_and_hard_cases["text"].astype(str).isin(test_texts)
    ].reset_index(drop=True)
    if real_dev.empty:
        raise ValueError("No real development rows remain after excluding the locked test set.")
    if len(real_dev) < 5:
        raise ValueError("At least five real development rows are required for cross-validation.")

    print(
        f"Training data: {len(syn)} synthetic and "
        f"{len(real_dev)} real/hard-case development rows."
    )
    print(f"Hard-case rows loaded: {len(hard_cases)}.")
    print(f"Locked test rows excluded from training: {len(locked_test)}.")
    print(f"Using real data file: {real_path.name}")

    encoder = load_sentence_encoder(MODEL_NAME)
    prototypes = encode_learning_prototypes(encoder)
    syn_texts = syn["text"].astype(str).tolist()
    dev_texts = real_dev["text"].astype(str).tolist()
    syn_embeddings = encode_texts(encoder, syn_texts)
    dev_embeddings = encode_texts(encoder, dev_texts)

    rule_predictions = np.array([learning_rule(text) for text in dev_texts])
    rule_report = classification_report(
        real_dev["learning"], rule_predictions, zero_division=0
    )
    print("\n=== Strict learning rule on real development rows ===")
    print(rule_report)

    kf = KFold(n_splits=5, shuffle=True, random_state=42)
    cross_validation_predictions = np.zeros((len(real_dev), len(labels)), dtype=int)
    for train_indices, test_indices in kf.split(real_dev):
        fold_real = real_dev.iloc[train_indices]
        train_texts = syn_texts + fold_real["text"].astype(str).tolist()
        train_embeddings = np.vstack(
            (syn_embeddings, dev_embeddings[train_indices])
        )
        vectorizer = make_vectorizer()
        train_lexical = vectorizer.fit_transform(train_texts)
        train_features = combine_hybrid_features(
            train_lexical, train_embeddings, prototypes
        )
        test_lexical = vectorizer.transform(
            real_dev.iloc[test_indices]["text"].astype(str).tolist()
        )
        test_features = combine_hybrid_features(
            test_lexical, dev_embeddings[test_indices], prototypes
        )

        train_labels = pd.concat(
            [syn[labels], fold_real[labels]], ignore_index=True
        )
        sample_weights = np.concatenate(
            (np.ones(len(syn)), np.full(len(fold_real), REAL_WEIGHT))
        )
        classifier = make_classifier()
        classifier.fit(train_features, train_labels, sample_weight=sample_weights)
        cross_validation_predictions[test_indices] = classifier.predict(test_features)

    cross_validation_predictions[:, LEARNING_INDEX] = np.maximum(
        cross_validation_predictions[:, LEARNING_INDEX], rule_predictions
    )
    outcome_rule_predictions = np.array([outcome_rule(text) for text in dev_texts])
    cross_validation_predictions[:, OUTCOME_INDEX] = np.maximum(
        cross_validation_predictions[:, OUTCOME_INDEX], outcome_rule_predictions
    )
    tools_rule_predictions = np.array(
        [int(bool(extract_tools_and_topics(text)[0])) for text in dev_texts]
    )
    cross_validation_predictions[:, TOOLS_INDEX] = np.maximum(
        cross_validation_predictions[:, TOOLS_INDEX], tools_rule_predictions
    )
    print("\n=== Hybrid model plus learning rule, real development cross-validation ===")
    print(
        classification_report(
            real_dev[labels],
            cross_validation_predictions,
            target_names=labels,
            zero_division=0,
        )
    )

    vectorizer = make_vectorizer()
    all_train_texts = syn_texts + dev_texts
    all_train_embeddings = np.vstack((syn_embeddings, dev_embeddings))
    train_lexical = vectorizer.fit_transform(all_train_texts)
    train_features = combine_hybrid_features(
        train_lexical, all_train_embeddings, prototypes
    )
    train_labels = pd.concat([syn[labels], real_dev[labels]], ignore_index=True)
    sample_weights = np.concatenate(
        (np.ones(len(syn)), np.full(len(real_dev), REAL_WEIGHT))
    )
    classifier = make_classifier()
    classifier.fit(train_features, train_labels, sample_weight=sample_weights)

    bundle = {
        "format_version": FORMAT_VERSION,
        "model_name": MODEL_NAME,
        "vectorizer": vectorizer,
        "classifier": classifier,
        "prototype_embeddings": prototypes,
    }
    joblib.dump(bundle, OUTPUT_PATH)
    print(f"Saved hybrid model to {OUTPUT_PATH.name}.")
    print("The locked test set was excluded and not scored.")


if __name__ == "__main__":
    main()
