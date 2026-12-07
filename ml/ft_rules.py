import numpy as np

from checker_features import (
    LEARNING_INDEX,
    OUTCOME_INDEX,
    TOOLS_INDEX,
    WHAT_DONE_INDEX,
    learning_rule,
    outcome_rule,
    outcome_vetoed,
)
from rules_extra import learning_vetoed, task_rule
from suggestions import extract_tools_and_topics, normalize_text


MIN_WORDS = 8
TOOLS_MIN_PROB = 0.8


def apply_rules(text: str, preds: np.ndarray, probs: np.ndarray) -> np.ndarray:
    """Apply the shared API/CV rule overrides."""
    normalized = normalize_text(text)
    result = np.asarray(preds, dtype=int).copy()
    if len(normalized.split()) < MIN_WORDS:
        tools, _ = extract_tools_and_topics(normalized)
        result[:] = 0
        result[TOOLS_INDEX] = int(bool(tools))
        return result

    tools, _ = extract_tools_and_topics(normalized)
    result[TOOLS_INDEX] = int(
        bool(tools) or float(probs[TOOLS_INDEX]) >= TOOLS_MIN_PROB
    )
    result[WHAT_DONE_INDEX] = max(result[WHAT_DONE_INDEX], task_rule(normalized))
    if outcome_vetoed(normalized):
        result[OUTCOME_INDEX] = 0
    else:
        result[OUTCOME_INDEX] = max(result[OUTCOME_INDEX], outcome_rule(normalized))
    if learning_vetoed(normalized):
        result[LEARNING_INDEX] = 0
    else:
        result[LEARNING_INDEX] = max(result[LEARNING_INDEX], learning_rule(normalized))
    return result
