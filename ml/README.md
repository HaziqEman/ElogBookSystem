# Student entry checker

The checker combines character/word TF-IDF with multilingual MiniLM sentence
embeddings. Learning detection also uses positive and negative English/Malay
prototype examples. A lightweight local suggestion module recognizes common
tool names and extracts relevant topic words for contextual prompts.

## Set up and run

Use Python 3.10 and install the dependencies from this folder:

```powershell
cd ml
python -m pip install -r requirements.txt
python train.py
uvicorn app:app --host 0.0.0.0 --port 8001
```

The trainer uses `real_entries_clean_updated.csv` by default, falls back to
`real_entries_clean.csv`, and accepts `REAL_ENTRIES_FILE` to select another
CSV. It also reads `hard_cases.csv`, which uses the same `text` and four label
columns; its rows are added to the development data and use the same training
weight as other real entries. A hard-case row replaces a duplicate text from
the selected real CSV. It reads only `text` and the four label columns. The existing
`real_test_LOCKED.csv` is required, excluded from training, and never recreated
or scored by this script.

Training creates `checker_hybrid.joblib` without replacing the existing
`checker.joblib`. The artifact is ignored by Git and should be deployed
alongside `app.py` on the Python checker host; do not deploy the raw student
CSV files. Treat the trained artifact as private because it was learned from
student entries. The first training run downloads
`sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2`; Hugging Face
caches it locally for later offline use. The app loads from cache only and
fails clearly if the model is missing. On a separate checker host, populate the
cache before starting the app:

```powershell
python -c "from sentence_transformers import SentenceTransformer; SentenceTransformer('sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2')"
```

For hosted deployments, configure `HF_HOME` to a persistent cache location
before populating it so the model survives restarts.

Run the focused feature tests from this folder with:

```powershell
python -m unittest test_checker_features.py test_suggestions.py
```

After training is complete, run the final locked-set evaluation separately:

```powershell
python evaluate_locked.py
```

This evaluates the saved model through the same checker logic used by the API
and does not retrain or modify the model. Do not use the locked-set results to
tune this model; if you do, reserve a new untouched test set for future final
evaluation.

## Approach B (experimental)

Run the resumable CPU-only comparison from this folder:

```powershell
powershell -ExecutionPolicy Bypass -File .\run_all.ps1
```

The locked test set is evaluated once at the end. Do not tune on its results.
