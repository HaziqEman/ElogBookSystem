"""
Regression tests for the logbook entry checker.

Put this file next to your other tests in ml/ and run:  pytest -q
(TestClient needs httpx: pip install httpx)

Expected vectors are [what_done, tools, outcome, learning]; None = don't care.
If your /check response uses other key names, change only got() below.
Every failure is a "hard case": copy it into your hard-cases file with the
correct labels and use it in the next training round.
"""
import re
import time

import pytest
from fastapi.testclient import TestClient

from app import app

client = TestClient(app)
KEYS = ["what_done", "tools", "outcome", "learning"]


def check(text):
    r = client.post("/check", json={"text": text})
    assert r.status_code < 500, r.text
    return r.json()


def got(res):
    # Adjust here if your response is shaped differently.
    return [int(res["criteria"][k] == "ok") for k in KEYS]


# ---------------------------------------------------------------- criteria
# All of these have 8+ words so they go through the classifier, not the
# short-entry fallback.
CASES = [
    # good entries
    ("Fixed the login redirect bug in the student module using Laravel middleware. "
     "Tested on 3 accounts and it works now. I learned that route groups apply middleware.",
     [1, 1, 1, 1]),
    ("Siap modul kehadiran guna PHP dan MySQL, dah test dan berjaya.", [1, 1, 1, 0]),
    ("Hari ini saya fix bug kat login page guna Laravel, dah test semua okay.", [1, 1, 1, 0]),
    ("Arranged 120 books on shelves using LCC and updated the records in OPAC.", [1, 1, 1, 0]),
    ("I help my boss fix computer and setup server. It worked fine, the setup help improve the wifi. "
     "I use Netacad for this task. Setup the computer is my task.", [1, 1, 1, 0]),
    ("Present the system proposal to my supervisor. The result is still in progress. I use Canva.",
     [1, 1, 1, 0]),
    # all caps (regression: "TESTED AND WORKS" was missed)
    ("BUILT THE ADMIN DASHBOARD USING LARAVEL. TESTED AND WORKS.", [1, 1, 1, 0]),
    # vague entries must stay empty
    ("Did some work on the system and helped with other things today.", [0, 0, 0, 0]),
    ("Hari ini buat kerja biasa dan bantu apa yang patut sahaja.", [0, 0, 0, 0]),
    ("Attended the meeting and listened to the briefing from the manager.", [0, 0, 0, 0]),
    # tools
    ("So today we built website for our company using JAVA.", [None, 1, 0, 0]),
    ("Used java for the website and the booking page this week.", [None, 1, None, None]),
    ("Used JavaScript to validate the registration form on the client side.", [1, 1, None, 0]),
    ("Edited the data in Google Dokumen and sent it to my supervisor.", [1, 1, None, None]),
    ("Fixed a memory leak in the C++ parser and ran the unit tests again.", [1, 1, None, 0]),
    ("Used some tools to finish the report that my supervisor asked for.", [None, 0, None, None]),
    ("I will go to the library to return the books after lunch today.", [None, 0, 0, None]),
    # outcome: positives
    ("For today we built website with the guideline from our supervisor. I manage to finish it. We use vs studio code",
     [1, 1, 1, 0]),
    ("Managed to arrange 120 books on the shelves before lunch today at the library.", [1, 0, 1, 0]),
    ("Finished the report page and it passed all the tests today.", [1, 0, 1, 0]),
    ("Tested the form on 3 accounts and everything works now.", [1, 0, 1, 0]),
    ("Fixed the bug but it still fails on the last test case.", [1, 0, 1, 0]),
    # outcome: false-positive guards (activity, hope, future)
    ("I will finish the website tomorrow and hope it works when I test it on the server.", [None, 0, 0, 0]),
    ("Started working on the payment page and planned to continue it tomorrow.", [1, 0, 0, 0]),
    ("I hope the new report page works tomorrow when I test it.", [None, 0, 0, 0]),
    ("Today I will test whether the login page works on mobile.", [None, 0, 0, 0]),
    # learning
    ("I learned how to set up the .env file for the database today.", [None, None, None, 1]),
    ("Saya sedar pengesahan perlu dibuat di pelayan juga, bukan di borang sahaja.", [None, 0, None, 1]),
    ("I noticed that writing small tests first saves time when fixing bugs.", [None, None, None, 1]),
    ("Learned nothing new today because it was the same routine as yesterday.", [0, 0, 0, 0]),
    ("Mr Ali taught me how to use the cutting machine for the posters.", [None, 1, None, 0]),
    ("Studied the LibGuide interface for a few hours after I got access.", [None, 1, None, 0]),
]


@pytest.mark.parametrize("text,expected", CASES)
def test_criteria(text, expected):
    actual = got(check(text))
    for key, want, have in zip(KEYS, expected, actual):
        if want is not None:
            assert have == want, f"{key}: expected {want}, got {have} for: {text}"


# ------------------------------------------------------- suggestion quality
# Catches the old "website and our" / "fixed and bug" style of output.
BAD_PHRASE = re.compile(
    r"\b(for|on|of) (our|and|the|fixed|edited|siap|learned|ali|so)\b|\b\w+ and our\b",
    re.I,
)


@pytest.mark.parametrize("text,expected", CASES)
def test_suggestions_are_clean(text, expected):
    res = check(text)
    assert len(res["suggestions"]) <= 2
    for s in res["suggestions"]:
        assert not BAD_PHRASE.search(s), s


def test_no_tool_question_when_tool_is_named():
    res = check("Used Java for the website and the booking page this week.")
    assert not any("tool" in s.lower() for s in res["suggestions"])


def test_suggestions_do_not_repeat_rule_satisfied_task():
    text = (
        "I help my boss fix computer and setup server. It worked fine, the setup "
        "help improve the wifi. I use Netacad for this task. Setup the computer "
        "is my task."
    )
    res = check(text)

    assert res["criteria"]["what_done"] == "ok"
    assert not any("specific part" in suggestion.lower() for suggestion in res["suggestions"])


def test_suggestions_accept_explicit_in_progress_status():
    res = check(
        "Present the system proposal to my supervisor. "
        "The result is still in progress. I use Canva."
    )

    assert res["criteria"]["what_done"] == "ok"
    assert res["criteria"]["outcome"] == "ok"
    assert not any("Did you finish" in suggestion for suggestion in res["suggestions"])


# ------------------------------------------------------ short-entry fallback
def test_short_entry_with_known_tool_is_acknowledged():
    res = check("Studied the LibGuide interface.")
    assert res["criteria"]["tools"] == "ok"
    text = " ".join(res["suggestions"]) + " " + str(res.get("acknowledged") or "")
    assert "LibGuide" in text


def test_short_entry_without_tool_gets_generic_prompt():
    res = check("Did some work today.") 
    assert res["criteria"]["tools"] != "ok"
    assert "2 to 3 sentences" in " ".join(res["suggestions"])


# ---------------------------------------------------- input normalisation
def test_case_does_not_change_result():
    a = got(check("BUILT THE ADMIN DASHBOARD USING LARAVEL. TESTED AND WORKS."))
    b = got(check("built the admin dashboard using laravel. tested and works."))
    assert a == b


def test_curly_quotes_and_newlines_do_not_change_result():
    a = got(check("Fixed the \u201clogin\u201d bug using Laravel.\n"
                  "Tested it on 3 accounts and it\u2019s working now."))
    b = got(check('Fixed the "login" bug using Laravel. '
                  "Tested it on 3 accounts and it's working now."))
    assert a == b


def test_real_name_does_not_change_result():
    # Training data used [NAME]; real drafts will contain real names.
    a = got(check("Mr Ahmad taught me how to scan journals in the archive unit."))
    b = got(check("Mr [NAME] taught me how to scan journals in the archive unit."))
    assert a == b


# ----------------------------------------------------------- robustness
@pytest.mark.parametrize("text", [
    "",
    "ok",
    "12345 !!! ???",
    "Fixed the bug \U0001F680 \u2013 tested it and it works now using Laravel.",
])
def test_odd_input_does_not_crash(text):
    check(text)


def test_long_entry_is_fast():
    text = "Fixed the login bug using Laravel and tested it on three accounts. " * 30
    start = time.time()
    check(text)
    assert time.time() - start < 2
