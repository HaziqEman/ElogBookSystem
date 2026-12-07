"""
Extra rules that can VETO or ADD criteria on top of the model.
Import into app.py:  from rules_extra import task_rule, learning_vetoed
"""
import re

from checker_features import learning_rule

# ---- what_done: a task verb followed shortly by a concrete object (English / Malay / mixed)
_TASK_VERB = (
    r"(?:siap|siapkan|bina|membina|tambah|menambah|betul|betulkan|membetulkan|"
    r"baiki|membaiki|fix|fixed|built|build|created|create|added|add|wrote|write|"
    r"updated|update|designed|design|arranged|shelved|scanned|installed|developed|"
    r"implemented|buat|membuat|set\s*up|setup|install|configure|configured|"
    r"repair|repaired|troubleshoot|troubleshot|present|presented)"
)
_TASK_OBJ = (
    r"(?:modul|module|halaman|page|borang|form|ciri|feature|bug|ralat|error|"
    r"laporan|report|poster|sistem|system|dashboard|login|api|fungsi|function|"
    r"buku|books?|rekod|records?|fail|files?|computers?|pc|komputer|server|"
    r"pelayan|wi-?fi|network|rangkaian|router|printer|proposal|presentation)"
)
_TASK_RE = re.compile(rf"\b{_TASK_VERB}\b(?:\s+\w+){{0,4}}?\s+\b{_TASK_OBJ}\b", re.I)


def task_rule(text: str) -> int:
    return int(bool(_TASK_RE.search(text)))


# ---- learning vetoes (your strict rules: v1.1 / v1.2)
_NOTHING = re.compile(r"nothing\s+new|learn(?:ed|t)?\s+nothing|tiada\s+benda\s+baharu|takde\s+benda\s+baru", re.I)
_TAUGHT = re.compile(r"\b(taught|showed|explained|guided|briefed|demonstrated)\s+(me|us)\b|\bdiajar\b|\bdiberi\s+taklimat\b", re.I)
_OWN = re.compile(r"\b(i|we)\s+(learn(?:ed|t)|realis|realiz|noticed|now\s+understand)|\bsaya\s+(sedar|perasan|faham)|\bbaru\s+(tahu|sedar|faham)\b", re.I)
_STUDY = re.compile(r"\b(studied|reading|read)\b", re.I)
_HOW = re.compile(r"how\s+to|\bcara\b", re.I)


def learning_vetoed(text: str) -> bool:
    if _NOTHING.search(text):
        return True
    if task_rule(text) and not learning_rule(text):
        return True
    if _TAUGHT.search(text) and not _OWN.search(text):
        return True
    if _STUDY.search(text) and not _OWN.search(text) and not _HOW.search(text):
        return True
    return False
