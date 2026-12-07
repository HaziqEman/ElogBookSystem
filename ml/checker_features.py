import re
from typing import Mapping, Sequence

import numpy as np
from scipy.sparse import csr_matrix, hstack
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.pipeline import FeatureUnion

MODEL_NAME = "sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2"
FORMAT_VERSION = 1
LABELS = ["what_done", "tools", "outcome", "learning"]
WHAT_DONE_INDEX = LABELS.index("what_done")
TOOLS_INDEX = LABELS.index("tools")
OUTCOME_INDEX = LABELS.index("outcome")
LEARNING_INDEX = LABELS.index("learning")

LEARNING_PROTOTYPES = {
    "positive": [
        "I realised why the workflow was failing.",
        "I now understand how the database relationship works.",
        "Saya baru faham cara proses pengesahan berfungsi.",
        "Saya perasan susunan data menyebabkan ralat.",
        "Baru sedar kenapa halaman tidak memaparkan rekod.",
        "I learned how the API passes data to the page.",
        "Saya faham sekarang fungsi middleware.",
        "Now I see why the test failed.",
        "I discovered that the wrong route caused the issue.",
        "Saya belajar cara menggunakan Git branch.",
        "I understand the difference between authentication and authorization.",
        "Saya dapati data perlu disahkan sebelum disimpan.",
        "I noticed that a missing field caused the error.",
        "Baru tahu bagaimana sistem menyimpan gambar.",
        "I figured out how to resolve the conflict.",
        "Saya menyedari penggunaan cache mempercepatkan carian.",
    ],
    "negative": [
        "I worked on the login page today.",
        "Today I attended a team meeting.",
        "I continued arranging books in the library.",
        "Saya membuat kerja rutin di kaunter hari ini.",
        "Saya menghadiri taklimat bersama penyelia.",
        "I edited the report and saved the file.",
        "We tested the form and submitted the results.",
        "Saya menyusun buku mengikut nombor panggilan.",
        "I started building the website for the company.",
        "Today we used Canva to prepare presentation slides.",
        "Saya memasukkan rekod baharu ke dalam sistem.",
        "I fixed the page and deployed the update.",
        "We discussed the project schedule with the team.",
        "Saya mencetak dokumen untuk program esok.",
        "I continued reading the documentation.",
        "Saya membantu menyediakan bahan untuk aktiviti.",
    ],
}

LEARN_YES = re.compile(
    r"\b(i|we)\s+(have\s+|also\s+|now\s+)?(learn(ed|t)?|realis(e|ed)|realiz(e|ed)|noticed|found out|understand)\b"
    r"|\blearn(ed|t)\b"
    r"|\blearn(ed|t)\s+(about|how|that|what|to)\b"
    r"|\bnow i understand\b"
    r"|\bit is shown that\b"
    r"|\bbaru\s+(sedar|tahu|faham)\b"
    r"|\bsekarang\s+(baru\s+)?(saya\s+)?faham\b"
    r"|\b(saya|aku)\s+(belajar|perasan|sedar|dapati|faham)\b"
    r"|\bbelajar\s+(bahawa|yang)\b",
    re.IGNORECASE,
)
LEARN_NO = re.compile(
    r"learn(ed|t)?\s+nothing|tiada\s+benda\s+baharu|takde\s+benda\s+baru",
    re.IGNORECASE,
)
OUTCOME_CLUES = re.compile(
    r"\b(?:no|without)\s+(?:any\s+)?(?:issues?|problems?|errors?)\b"
    r"|\b(?:completed|finished|done|uploaded|submitted|resolved|fixed|deployed|passed|failed|approved|broken)\b"
    r"|\btested\s+and\s+(?:it\s+)?works?\b"
    r"|\b(?:it|the\s+[a-z0-9_-]+)\s+(?:work(?:s|ed)?|function(?:s|ed)?)\b"
    r"|\b(?:siap|selesai|berjaya|gagal|berfungsi)\b"
    r"|\bmanage(?:d)?\s+to\b"
    r"|\b(?:still\s+(?:is\s+)?in\s+progress|(?:is|remains|currently)\s+in\s+progress|ongoing)\b"
    r"|\b(?:tiada|tak\s+ada|tidak\s+ada)\s+(?:sebarang\s+)?(?:isu|masalah|ralat)\b",
    re.IGNORECASE,
)
OUTCOME_FUTURE = re.compile(
    r"\b(?:i|we)\s+(?:hope|will|plan(?:ned)?\s+to|expect(?:ed)?\s+to)\b"
    r"[^.!?]{0,120}\b(?:work(?:s|ed)?|function(?:s|ed)?|pass(?:es|ed)?|"
    r"finish(?:es|ed)?|complete(?:s|d)?|submit(?:s|ted)?|upload(?:s|ed)?)\b",
    re.IGNORECASE,
)
OUTCOME_FINAL = re.compile(
    r"\b(?:no|without)\s+(?:any\s+)?(?:issues?|problems?|errors?)\b"
    r"|\b(?:completed|finished|done|uploaded|submitted|resolved|fixed|deployed|"
    r"passed|failed|approved|broken)\b"
    r"|\btested\s+and\s+(?:it\s+)?works?\b"
    r"|\b(?:still\s+(?:is\s+)?in\s+progress|(?:is|remains|currently)\s+in\s+progress|ongoing)\b"
    r"|\b(?:siap|selesai|berjaya|gagal|berfungsi)\b",
    re.IGNORECASE,
)


def learning_rule(text: str) -> int:
    value = str(text)
    return int(bool(LEARN_YES.search(value)) and not LEARN_NO.search(value))


def outcome_rule(text: str) -> int:
    value = str(text)
    if outcome_vetoed(value):
        return 0
    return int(bool(OUTCOME_CLUES.search(value)))


def outcome_vetoed(text: str) -> bool:
    value = str(text)
    return bool(OUTCOME_FUTURE.search(value) and not OUTCOME_FINAL.search(value))


def make_vectorizer() -> FeatureUnion:
    char = TfidfVectorizer(
        analyzer="char_wb", ngram_range=(2, 5), min_df=2, sublinear_tf=True
    )
    word = TfidfVectorizer(
        analyzer="word", ngram_range=(1, 2), min_df=2, sublinear_tf=True
    )
    return FeatureUnion([("char", char), ("word", word)])


def load_sentence_encoder(model_name: str = MODEL_NAME, local_files_only: bool = False):
    from sentence_transformers import SentenceTransformer

    return SentenceTransformer(
        model_name, device="cpu", local_files_only=local_files_only
    )


def encode_texts(encoder, texts: Sequence[str]) -> np.ndarray:
    return np.asarray(
        encoder.encode(
            list(texts),
            convert_to_numpy=True,
            normalize_embeddings=True,
            show_progress_bar=False,
        ),
        dtype=np.float32,
    )


def encode_learning_prototypes(encoder) -> dict:
    return {
        label: encode_texts(encoder, examples)
        for label, examples in LEARNING_PROTOTYPES.items()
    }


def prototype_similarity_features(
    embeddings: np.ndarray, prototype_embeddings: Mapping[str, np.ndarray]
) -> np.ndarray:
    positive = np.asarray(embeddings) @ np.asarray(prototype_embeddings["positive"]).T
    negative = np.asarray(embeddings) @ np.asarray(prototype_embeddings["negative"]).T
    return np.column_stack((positive.max(axis=1), negative.max(axis=1)))


def combine_hybrid_features(
    lexical_features,
    embeddings: np.ndarray,
    prototype_embeddings: Mapping[str, np.ndarray],
):
    similarities = prototype_similarity_features(embeddings, prototype_embeddings)
    return hstack(
        (
            lexical_features,
            csr_matrix(embeddings, dtype=np.float32),
            csr_matrix(similarities, dtype=np.float32),
        ),
        format="csr",
    )
