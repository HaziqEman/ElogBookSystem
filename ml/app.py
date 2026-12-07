import os
from pathlib import Path

import joblib
import numpy as np
from fastapi import FastAPI
from pydantic import BaseModel

from checker_features import (
    FORMAT_VERSION,
    LABELS,
    LEARNING_INDEX,
    OUTCOME_INDEX,
    TOOLS_INDEX,
    WHAT_DONE_INDEX,
    combine_hybrid_features,
    encode_texts,
    learning_rule,
    load_sentence_encoder,
    outcome_rule,
    outcome_vetoed,
)
from suggestions import (
    extract_tools_and_topics,
    generate_suggestions,
    normalize_text,
    short_draft_reply,
)
from rules_extra import learning_vetoed, task_rule
import ft_rules

BASE_DIR = Path(__file__).resolve().parent
BUNDLE_PATH = BASE_DIR / "checker_hybrid.joblib"
MIN_WORDS = 8
TOOLS_MIN_PROB = ft_rules.TOOLS_MIN_PROB
CHECKER_BACKEND = (os.environ.get("CHECKER_BACKEND") or "hybrid").strip().lower()
if CHECKER_BACKEND not in {"hybrid", "ft"}:
    raise ValueError(
        "CHECKER_BACKEND must be 'hybrid' or 'ft'; "
        f"received {CHECKER_BACKEND!r}."
    )

ft_checker = None
if CHECKER_BACKEND == "ft":
    FINE_TUNED_DIR = BASE_DIR / "checker_ft"
    THRESHOLDS_PATH = FINE_TUNED_DIR / "thresholds.json"
    if not FINE_TUNED_DIR.is_dir():
        raise FileNotFoundError(
            f"Fine-tuned checker directory is missing: {FINE_TUNED_DIR}"
        )
    if not THRESHOLDS_PATH.is_file():
        raise FileNotFoundError(
            f"Fine-tuned checker thresholds are missing: {THRESHOLDS_PATH}"
        )

    from ft_model import FineTunedChecker

    ft_checker = FineTunedChecker(FINE_TUNED_DIR)
else:
    if not BUNDLE_PATH.is_file():
        raise FileNotFoundError(
            f"Hybrid model is missing at {BUNDLE_PATH}. Run train.py from the ml folder first."
        )

    bundle = joblib.load(BUNDLE_PATH)
    if bundle.get("format_version") != FORMAT_VERSION:
        raise RuntimeError(
            "Hybrid model format is incompatible. Retrain it with the current train.py."
        )

    vectorizer = bundle["vectorizer"]
    classifier = bundle["classifier"]
    prototype_embeddings = bundle["prototype_embeddings"]
    encoder = load_sentence_encoder(bundle["model_name"], local_files_only=True)

app = FastAPI()


class Draft(BaseModel):
    text: str


def positive_probabilities(features) -> list:
    outputs = classifier.predict_proba(features)
    probabilities = []
    for estimator, output in zip(classifier.estimators_, outputs):
        positive_indices = np.flatnonzero(np.asarray(estimator.classes_) == 1)
        if len(positive_indices) != 1:
            raise RuntimeError(
                "The checker classifier is missing a positive class for a label."
            )
        probabilities.append(float(output[0, positive_indices[0]]))
    return probabilities


@app.post("/check")
def check(draft: Draft):
    text = normalize_text(draft.text)
    if len(text.split()) < MIN_WORDS:
        short_reply = short_draft_reply(text)
        criteria = {label: "missing" for label in LABELS}
        if short_reply["tools_detected"]:
            criteria["tools"] = "ok"
        return {
            "score": int(criteria["tools"] == "ok"),
            "criteria": criteria,
            **short_reply,
        }

    if ft_checker is not None:
        probabilities = ft_checker.predict_proba([text])[0]
        predictions = (probabilities >= ft_checker.thresholds).astype(int)
        predictions = ft_rules.apply_rules(text, predictions, probabilities)

        criteria = {
            label: ("ok" if int(prediction) == 1 else "missing")
            for label, prediction in zip(LABELS, predictions)
        }
        thresholds = ft_checker.thresholds.tolist()
        thresholds[TOOLS_INDEX] = max(thresholds[TOOLS_INDEX], TOOLS_MIN_PROB)
        probs_for_suggestions = [
            1.0 if int(predictions[index]) else float(probabilities[index])
            for index in range(len(LABELS))
        ]
        suggestion_result = generate_suggestions(
            text, probs_for_suggestions, thresholds=thresholds
        )
        return {
            "acknowledged": None,
            "score": int(sum(int(prediction) for prediction in predictions)),
            "criteria": criteria,
            **suggestion_result,
        }

    embeddings = encode_texts(encoder, [text])
    lexical_features = vectorizer.transform([text])
    features = combine_hybrid_features(
        lexical_features, embeddings, prototype_embeddings
    )
    predictions = classifier.predict(features)[0].copy()
    probabilities = positive_probabilities(features)

    tools_found, _ = extract_tools_and_topics(text)
    predictions[TOOLS_INDEX] = int(
        bool(tools_found) or probabilities[TOOLS_INDEX] >= TOOLS_MIN_PROB
    )
    predictions[WHAT_DONE_INDEX] = max(
        predictions[WHAT_DONE_INDEX], task_rule(text)
    )
    if outcome_vetoed(text):
        predictions[OUTCOME_INDEX] = 0
    else:
        predictions[OUTCOME_INDEX] = max(
            predictions[OUTCOME_INDEX], outcome_rule(text)
        )
    if learning_vetoed(text):
        predictions[LEARNING_INDEX] = 0
    else:
        predictions[LEARNING_INDEX] = max(
            predictions[LEARNING_INDEX], learning_rule(text)
        )

    criteria = {
        label: ("ok" if int(prediction) == 1 else "missing")
        for label, prediction in zip(LABELS, predictions)
    }
    thresholds = bundle.get("thresholds")
    if thresholds is None:
        thresholds = [0.5] * len(LABELS)
    thresholds = list(thresholds)
    thresholds[TOOLS_INDEX] = max(thresholds[TOOLS_INDEX], TOOLS_MIN_PROB)
    probs_for_suggestions = [
        1.0 if int(predictions[index]) else float(probabilities[index])
        for index in range(len(LABELS))
    ]
    suggestion_result = generate_suggestions(
        text, probs_for_suggestions, thresholds=thresholds
    )
    return {
        "acknowledged": None,
        "score": int(sum(int(prediction) for prediction in predictions)),
        "criteria": criteria,
        **suggestion_result,
    }
