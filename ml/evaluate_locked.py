from pathlib import Path

import pandas as pd
from sklearn.metrics import classification_report

from checker_features import LABELS

BASE_DIR = Path(__file__).resolve().parent
LOCKED_TEST_PATH = BASE_DIR / "real_test_LOCKED.csv"


def main() -> None:
    if not LOCKED_TEST_PATH.is_file():
        raise FileNotFoundError(f"Locked test set not found: {LOCKED_TEST_PATH}")

    required_columns = ["text", *LABELS]
    frame = pd.read_csv(LOCKED_TEST_PATH)
    missing_columns = [column for column in required_columns if column not in frame]
    if missing_columns:
        raise ValueError(
            "Locked test set is missing required columns: "
            + ", ".join(missing_columns)
        )
    if frame[required_columns].isna().any().any():
        raise ValueError("Locked test set contains missing text or label values.")
    if not frame[LABELS].isin([0, 1]).all().all():
        raise ValueError("Locked test labels must be binary values (0 or 1).")

    from app import Draft, check

    actual = frame[LABELS].astype(int).to_numpy()
    predicted = []
    for text in frame["text"].astype(str):
        result = check(Draft(text=text))
        predicted.append(
            [int(result["criteria"][label] == "ok") for label in LABELS]
        )

    print(f"Scored {len(frame)} entries from the locked test set.")
    print(
        classification_report(
            actual,
            predicted,
            target_names=LABELS,
            zero_division=0,
        )
    )
    print("Evaluation only: the model artifact was not changed.")


if __name__ == "__main__":
    main()
