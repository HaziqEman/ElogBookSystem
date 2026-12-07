import importlib
import json
import math
import os
import statistics
import time
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

BASE_DIR = Path(__file__).resolve().parent
CHECKER_DIR = BASE_DIR / "checker_ft"
THRESHOLDS_PATH = CHECKER_DIR / "thresholds.json"

if not CHECKER_DIR.is_dir():
    pytest.skip("checker_ft/ is missing; train the final FT model first.", allow_module_level=True)
if not THRESHOLDS_PATH.is_file():
    pytest.skip(
        "checker_ft/thresholds.json is missing; run compare_cv.py first.",
        allow_module_level=True,
    )

from checker_features import LABELS


@pytest.fixture(scope="module")
def ft_client():
    os.environ["CHECKER_BACKEND"] = "ft"
    os.environ["HF_HUB_OFFLINE"] = "1"
    app_module = importlib.import_module("app")
    app_module = importlib.reload(app_module)
    from ft_model import FineTunedChecker

    if not any(
        isinstance(value, FineTunedChecker)
        for value in vars(app_module).values()
    ):
        pytest.fail(
            "app did not select FineTunedChecker for CHECKER_BACKEND='ft'; "
            "refusing to run these checks against the hybrid backend."
        )
    with TestClient(app_module.app) as client:
        yield client


def _check(client, text):
    response = client.post("/check", json={"text": text})
    assert response.status_code < 500, response.text
    return response.json()


def test_response_shape(ft_client):
    result = _check(
        ft_client,
        "Completed the archive catalogue update using LibGuide and checked every record.",
    )
    assert {
        "acknowledged",
        "score",
        "criteria",
        "suggestions",
        "tools_detected",
        "topics_detected",
    }.issubset(result)
    assert set(result["criteria"]) == set(LABELS)
    assert all(value in {"ok", "missing"} for value in result["criteria"].values())
    assert result["score"] == sum(value == "ok" for value in result["criteria"].values())
    assert len(result["suggestions"]) <= 2


def test_short_entry_fallback(ft_client):
    studied = _check(ft_client, "Studied the LibGuide interface.")
    assert studied["criteria"]["tools"] == "ok"
    assert "libguide" in json.dumps(studied).casefold()

    vague = _check(ft_client, "Did some work today.")
    assert any("2 to 3 sentences" in item for item in vague["suggestions"])


def test_regression_cases_parity(ft_client):
    from test_regression_cases import CASES

    mismatches = []
    for text, expected in CASES:
        response = ft_client.post("/check", json={"text": text})
        if response.status_code >= 500:
            mismatches.append((text, "response", 200, response.status_code))
            continue
        criteria = response.json().get("criteria", {})
        for label, want in zip(LABELS, expected):
            if want is None:
                continue
            got = int(criteria.get(label) == "ok")
            if got != want:
                mismatches.append((text, label, want, got))
    if mismatches:
        lines = [
            f"text={text!r}, label={label}, expected={expected!r}, got={got!r}"
            for text, label, expected, got in mismatches
        ]
        pytest.fail("FT regression mismatches:\n" + "\n".join(lines))


def test_thresholds_file():
    config = json.loads(THRESHOLDS_PATH.read_text(encoding="utf-8"))
    assert config["label_order"] == LABELS
    values = config["thresholds"]
    assert len(values) == len(LABELS) == 4
    assert all(
        isinstance(value, (int, float))
        and math.isfinite(value)
        and 0 <= value <= 1
        for value in values
    )


def test_deterministic(ft_client):
    text = "Completed the archive catalogue update using LibGuide and checked every record."
    results = [_check(ft_client, text) for _ in range(3)]
    assert all(item["criteria"] == results[0]["criteria"] for item in results[1:])
    assert all(item["score"] == results[0]["score"] for item in results[1:])


def test_case_and_whitespace_invariance(ft_client):
    upper = "BUILT THE ADMIN DASHBOARD USING LARAVEL. TESTED AND WORKS."
    lower = upper.lower()
    assert _check(ft_client, upper)["criteria"] == _check(ft_client, lower)["criteria"]

    curly = (
        "Fixed the \u201clogin\u201d bug using Laravel.\n"
        "Tested it on 3 accounts and it\u2019s working now."
    )
    plain = 'Fixed the "login" bug using Laravel. Tested it on 3 accounts and it\'s working now.'
    assert _check(ft_client, curly)["criteria"] == _check(ft_client, plain)["criteria"]


def test_name_invariance(ft_client):
    named = "Mr Ahmad taught me how to scan journals in the archive unit."
    anonymized = "Mr [NAME] taught me how to scan journals in the archive unit."
    assert _check(ft_client, named)["criteria"] == _check(ft_client, anonymized)["criteria"]


def test_odd_inputs_do_not_crash(ft_client):
    texts = [
        "",
        "ok",
        "12345 !!! ???",
        "Fixed the bug \U0001F680 \u2013 tested it and it works now using Laravel.",
        "word " * 400,
    ]
    for text in texts:
        assert _check(ft_client, text) is not None


def test_latency(ft_client):
    text = (
        "Today I reviewed journal records in the archive catalogue using LibGuide. "
        "I corrected several titles, checked each entry against the printed index, "
        "and saved the updates. My supervisor reviewed the section and confirmed "
        "that the records were accurate. I learned that consistent subject headings "
        "make searches easier. I also noted two records that need follow-up tomorrow. "
        "The work was finished before the end of the shift, and I documented the "
        "changes in the daily log."
    )
    _check(ft_client, text)
    elapsed = []
    for _ in range(20):
        started = time.perf_counter()
        _check(ft_client, text)
        elapsed.append(time.perf_counter() - started)
    average_ms = statistics.mean(elapsed) * 1000
    maximum_ms = max(elapsed) * 1000
    print(f"FT latency: average={average_ms:.1f} ms, max={maximum_ms:.1f} ms")
    assert average_ms < 500
    assert maximum_ms < 2000


def test_locked_set_not_in_training():
    import pandas as pd

    from finetune import load_training_data
    from suggestions import normalize_text

    locked_path = BASE_DIR / "real_test_LOCKED.csv"
    locked_texts = {
        normalize_text(text)
        for text in pd.read_csv(locked_path, usecols=["text"])[
            "text"
        ].dropna().astype(str)
    }
    synthetic, development = load_training_data()
    training_texts = set(synthetic["text"]) | set(development["text"])
    assert not (locked_texts & training_texts), (
        f"Training-data helper retained {len(locked_texts & training_texts)} locked text(s)."
    )
