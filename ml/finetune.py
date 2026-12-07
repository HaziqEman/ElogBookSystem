import argparse
import hashlib
import json
import math
import os
import random
import time
from pathlib import Path
from typing import Iterator, Sequence

import numpy as np
import pandas as pd
import torch
from sklearn.model_selection import GroupKFold
from torch.utils.data import DataLoader, Dataset, Sampler
from transformers import AutoModel, AutoTokenizer, get_linear_schedule_with_warmup

from ft_model import MeanPoolingModel
from suggestions import normalize_text
from train import find_real_data_path


BASE_DIR = Path(__file__).resolve().parent
RESULTS_DIR = BASE_DIR / "results"
MODEL_NAME = "sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2"
LABELS = ["what_done", "tools", "outcome", "learning"]
MAX_LENGTH = 256
DEFAULT_FOLDS = 5
REAL_WEIGHT = 5
SYNTHETIC_WEIGHT = 1


class EncodedTextDataset(Dataset):
    def __init__(
        self,
        texts: Sequence[str],
        labels: np.ndarray,
        tokenizer,
        sample_weights: np.ndarray | None = None,
    ) -> None:
        self.labels = torch.as_tensor(labels, dtype=torch.float32)
        if sample_weights is None:
            sample_weights = np.ones(len(texts), dtype=np.float32)
        self.sample_weights = torch.as_tensor(sample_weights, dtype=torch.float32)
        self.features = [
            tokenizer(
                text,
                truncation=True,
                max_length=MAX_LENGTH,
                padding=False,
            )
            for text in texts
        ]
        self.lengths = [len(feature["input_ids"]) for feature in self.features]

    def __len__(self) -> int:
        return len(self.features)

    def __getitem__(self, index: int) -> dict:
        return {
            **self.features[index],
            "labels": self.labels[index],
            "sample_weight": self.sample_weights[index],
        }


class DynamicPaddingCollator:
    def __init__(self, tokenizer) -> None:
        self.tokenizer = tokenizer

    def __call__(self, examples: list[dict]) -> dict[str, torch.Tensor]:
        labels = torch.stack([example["labels"] for example in examples])
        sample_weights = torch.stack(
            [example["sample_weight"] for example in examples]
        )
        features = [
            {
                key: value
                for key, value in example.items()
                if key not in {"labels", "sample_weight"}
            }
            for example in examples
        ]
        batch = self.tokenizer.pad(
            features,
            padding="longest",
            return_tensors="pt",
        )
        batch["labels"] = labels
        batch["sample_weights"] = sample_weights
        return batch


class LengthBucketBatchSampler(Sampler[list[int]]):
    """Shuffle data, then form shuffled batches from nearby sequence lengths."""

    def __init__(
        self,
        lengths: Sequence[int],
        batch_size: int,
        seed: int,
        bucket_multiplier: int = 20,
    ) -> None:
        self.lengths = list(lengths)
        self.batch_size = batch_size
        self.seed = seed
        self.bucket_size = batch_size * bucket_multiplier

    def __iter__(self) -> Iterator[list[int]]:
        rng = random.Random(self.seed)
        indices = list(range(len(self.lengths)))
        rng.shuffle(indices)

        batches = []
        for offset in range(0, len(indices), self.bucket_size):
            bucket = indices[offset : offset + self.bucket_size]
            bucket.sort(key=self.lengths.__getitem__)
            batches.extend(
                bucket[start : start + self.batch_size]
                for start in range(0, len(bucket), self.batch_size)
            )
        rng.shuffle(batches)
        return iter(batches)

    def __len__(self) -> int:
        return math.ceil(len(self.lengths) / self.batch_size)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Fine-tune the CPU-only multilingual logbook-entry classifier."
    )
    run_mode = parser.add_mutually_exclusive_group(required=True)
    run_mode.add_argument("--cv", action="store_true", help="Run cross-validation.")
    run_mode.add_argument(
        "--final",
        action="store_true",
        help="Train the final model on all development rows.",
    )
    parser.add_argument(
        "--cv-mode",
        choices=("group",),
        default="group",
        help="Use the shared fixed GroupKFold assignment on student_id.",
    )
    parser.add_argument(
        "--seeds",
        nargs="+",
        type=int,
        default=[1],
        help="One or more random seeds for CV (default: 1).",
    )
    parser.add_argument(
        "--folds-to-run",
        type=int,
        default=DEFAULT_FOLDS,
        help="Number of initial CV folds to run per seed (default: 5).",
    )
    parser.add_argument(
        "--epochs",
        type=int,
        default=5,
        help="Training epochs per fold or final run (default: 5).",
    )
    parser.add_argument(
        "--max-synthetic",
        type=int,
        default=3000,
        help="Maximum synthetic rows sampled each epoch (default: 3000).",
    )
    parser.add_argument("--batch-size", type=int, default=8)
    parser.add_argument("--learning-rate", type=float, default=3e-5)
    parser.add_argument("--model-name", default=MODEL_NAME)
    parser.add_argument("--seed", type=int, default=1)
    return parser


def load_training_data() -> tuple[pd.DataFrame, pd.DataFrame]:
    synthetic_path = BASE_DIR / "entries.csv"
    hard_cases_path = BASE_DIR / "hard_cases.csv"
    locked_test_path = BASE_DIR / "real_test_LOCKED.csv"
    real_path = find_real_data_path()

    for path in (synthetic_path, hard_cases_path, locked_test_path):
        if not path.is_file():
            raise FileNotFoundError(f"Required training data not found: {path}")

    required = ["text", *LABELS]
    synthetic = pd.read_csv(synthetic_path, usecols=required)
    real = pd.read_csv(real_path)
    hard_cases = pd.read_csv(hard_cases_path, usecols=required)
    locked = pd.read_csv(locked_test_path, usecols=["text"])

    for name, frame in (("real", real),):
        missing = [column for column in required if column not in frame.columns]
        if missing:
            raise ValueError(f"{name} data is missing columns: {', '.join(missing)}")

    locked_texts = {
        normalize_text(text)
        for text in locked["text"].dropna().astype(str)
    }
    synthetic = synthetic.dropna(subset=required).copy()
    synthetic["text"] = synthetic["text"].astype(str).map(normalize_text)
    synthetic = synthetic[~synthetic["text"].isin(locked_texts)].copy()
    synthetic = synthetic.drop_duplicates(subset=["text"], keep="last")
    real = real[required + (["student_id"] if "student_id" in real.columns else [])]
    real = real.dropna(subset=required).copy()
    real["text"] = real["text"].astype(str).map(normalize_text)
    real = real[~real["text"].isin(locked_texts)].copy()

    if "student_id" in real.columns:
        real["student_id"] = real["student_id"].fillna("").astype(str)
        missing_group = real["student_id"].eq("")
        real.loc[missing_group, "student_id"] = [
            f"MISSING_{index}" for index in real.index[missing_group]
        ]
    else:
        real["student_id"] = [f"MISSING_{index}" for index in real.index]
    real["_group"] = real["student_id"]

    hard_cases = hard_cases.dropna(subset=required).copy()
    hard_cases["text"] = hard_cases["text"].astype(str).map(normalize_text)
    hard_cases = hard_cases[~hard_cases["text"].isin(locked_texts)].copy()
    hard_cases["student_id"] = "HARD"
    hard_cases["_group"] = "HARD"
    real_and_hard = pd.concat([real, hard_cases], ignore_index=True)
    real_and_hard = real_and_hard.drop_duplicates(subset=["text"], keep="last")
    synthetic = synthetic[~synthetic["text"].isin(set(real_and_hard["text"]))].copy()

    for frame in (synthetic, real_and_hard):
        frame[LABELS] = frame[LABELS].astype(int)
    synthetic = synthetic.dropna(subset=["text"]).reset_index(drop=True)
    real_and_hard = real_and_hard.dropna(subset=["text"]).reset_index(drop=True)
    if synthetic.empty:
        raise ValueError("No synthetic training rows were found.")
    if real_and_hard.empty:
        raise ValueError("No real or hard-case development rows remain.")
    return synthetic, real_and_hard


def _text_hash(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def get_or_create_folds(
    dev_rows: pd.DataFrame,
    results_dir: Path = RESULTS_DIR,
) -> pd.DataFrame:
    results_dir.mkdir(parents=True, exist_ok=True)
    folds_path = results_dir / "folds.csv"
    expected = pd.DataFrame(
        {
            "row_index": np.arange(len(dev_rows), dtype=int),
            "text_hash": dev_rows["text"].astype(str).map(_text_hash),
            "student_id": dev_rows["student_id"].astype(str),
        }
    )

    if folds_path.is_file():
        existing = pd.read_csv(
            folds_path,
            dtype={"text_hash": str, "student_id": str},
        )
        required_columns = ["row_index", "text_hash", "student_id", "fold"]
        if list(existing.columns) != required_columns:
            raise ValueError(f"{folds_path} has an unexpected schema.")
        existing = existing.sort_values("row_index").reset_index(drop=True)
        expected = expected.sort_values("row_index").reset_index(drop=True)
        if not existing[["row_index", "text_hash", "student_id"]].equals(expected):
            raise ValueError(
                f"{folds_path} does not match the current normalized development rows."
            )
        if not existing["fold"].between(1, DEFAULT_FOLDS).all():
            raise ValueError(f"{folds_path} contains invalid fold numbers.")
        if set(existing["fold"].astype(int)) != set(range(1, DEFAULT_FOLDS + 1)):
            raise ValueError(f"{folds_path} must contain all five folds.")
        if existing.groupby("student_id")["fold"].nunique().gt(1).any():
            raise ValueError(f"{folds_path} splits a student across folds.")
        return existing

    splitter = GroupKFold(n_splits=DEFAULT_FOLDS)
    fold_ids = np.zeros(len(dev_rows), dtype=int)
    for fold_id, (_, validation_indices) in enumerate(
        splitter.split(dev_rows, groups=dev_rows["_group"]),
        start=1,
    ):
        fold_ids[validation_indices] = fold_id
    expected["fold"] = fold_ids

    temporary_path = folds_path.with_suffix(".csv.tmp")
    expected.to_csv(temporary_path, index=False)
    os.replace(temporary_path, folds_path)
    return expected


def fold_splits(
    dev_rows: pd.DataFrame,
    results_dir: Path = RESULTS_DIR,
) -> list[tuple[np.ndarray, np.ndarray]]:
    manifest = get_or_create_folds(dev_rows, results_dir)
    fold_ids = manifest["fold"].to_numpy(dtype=int)
    return [
        (np.flatnonzero(fold_ids != fold_id), np.flatnonzero(fold_ids == fold_id))
        for fold_id in range(1, DEFAULT_FOLDS + 1)
    ]


def set_seed(seed: int) -> None:
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)


def sample_synthetic_rows(
    synthetic: pd.DataFrame,
    max_synthetic: int,
    seed: int,
) -> pd.DataFrame:
    count = min(max_synthetic, len(synthetic))
    if count == len(synthetic):
        return synthetic
    return synthetic.sample(n=count, random_state=seed)


def make_training_loader(
    synthetic: pd.DataFrame,
    real: pd.DataFrame,
    tokenizer,
    args: argparse.Namespace,
    seed: int,
) -> DataLoader:
    sampled_synthetic = sample_synthetic_rows(
        synthetic,
        args.max_synthetic,
        seed,
    )
    training_rows = pd.concat([sampled_synthetic, real], ignore_index=True)
    sample_weights = np.concatenate(
        (
            np.full(len(sampled_synthetic), SYNTHETIC_WEIGHT, dtype=np.float32),
            np.full(len(real), REAL_WEIGHT, dtype=np.float32),
        )
    )
    dataset = EncodedTextDataset(
        training_rows["text"].astype(str).tolist(),
        training_rows[LABELS].to_numpy(dtype=np.float32),
        tokenizer,
        sample_weights,
    )
    sampler = LengthBucketBatchSampler(
        dataset.lengths,
        batch_size=args.batch_size,
        seed=seed,
    )
    return DataLoader(
        dataset,
        batch_sampler=sampler,
        collate_fn=DynamicPaddingCollator(tokenizer),
    )


def make_validation_loader(
    rows: pd.DataFrame,
    tokenizer,
    batch_size: int,
) -> DataLoader:
    dataset = EncodedTextDataset(
        rows["text"].astype(str).tolist(),
        rows[LABELS].to_numpy(dtype=np.float32),
        tokenizer,
    )
    return DataLoader(
        dataset,
        batch_size=batch_size,
        shuffle=False,
        collate_fn=DynamicPaddingCollator(tokenizer),
    )


def calculate_pos_weight(
    labels: np.ndarray,
    sample_weights: np.ndarray,
) -> torch.Tensor:
    weighted_labels = labels * sample_weights[:, None]
    positives = weighted_labels.sum(axis=0)
    negatives = ((1.0 - labels) * sample_weights[:, None]).sum(axis=0)
    if np.any(positives == 0):
        missing = [LABELS[i] for i in np.flatnonzero(positives == 0)]
        raise ValueError(
            "Training rows contain no positive examples for: " + ", ".join(missing)
        )
    return torch.as_tensor(negatives / positives, dtype=torch.float32)


def run_epoch(
    model,
    loader: DataLoader,
    optimizer,
    scheduler,
    device: torch.device,
    pos_weight: torch.Tensor,
    training: bool,
) -> tuple[float, np.ndarray | None, np.ndarray | None]:
    model.train(training)
    total_loss = 0.0
    total_examples = 0
    predictions = []
    targets = []

    context = torch.enable_grad if training else torch.inference_mode
    with context():
        for batch in loader:
            labels = batch.pop("labels").to(device)
            sample_weights = batch.pop("sample_weights").to(device)
            batch = {key: value.to(device) for key, value in batch.items()}
            logits = model(**batch)
            per_label_loss = torch.nn.functional.binary_cross_entropy_with_logits(
                logits,
                labels,
                pos_weight=pos_weight,
                reduction="none",
            )
            per_sample_loss = per_label_loss.mean(dim=1)
            loss = (per_sample_loss * sample_weights).sum() / sample_weights.sum()

            if training:
                optimizer.zero_grad(set_to_none=True)
                loss.backward()
                torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
                optimizer.step()
                scheduler.step()
            else:
                predictions.append(torch.sigmoid(logits).cpu().numpy())
                targets.append(labels.cpu().numpy())

            batch_size = labels.shape[0]
            total_loss += loss.item() * batch_size
            total_examples += batch_size

    predicted = np.concatenate(predictions) if predictions else None
    actual = np.concatenate(targets) if targets else None
    return total_loss / max(total_examples, 1), predicted, actual


def train_model(
    train_rows: pd.DataFrame,
    validation_rows: pd.DataFrame | None,
    synthetic: pd.DataFrame,
    args: argparse.Namespace,
    seed: int,
    fold_label: str,
    epoch_callback=None,
) -> tuple[MeanPoolingModel, object, np.ndarray | None, float]:
    fold_started = time.perf_counter()
    set_seed(seed)
    device = torch.device("cpu")
    tokenizer = AutoTokenizer.from_pretrained(args.model_name)
    encoder = AutoModel.from_pretrained(args.model_name)
    model = MeanPoolingModel(encoder, num_labels=len(LABELS)).to(device)
    optimizer = torch.optim.AdamW(model.parameters(), lr=args.learning_rate)
    validation_loader = (
        make_validation_loader(validation_rows, tokenizer, args.batch_size)
        if validation_rows is not None
        else None
    )
    epoch_seed = seed
    train_loader = make_training_loader(
        synthetic,
        train_rows,
        tokenizer,
        args,
        epoch_seed,
    )
    train_dataset = train_loader.dataset
    pos_weight = calculate_pos_weight(
        train_dataset.labels.numpy(),
        train_dataset.sample_weights.numpy(),
    ).to(device)
    total_steps = len(train_loader) * args.epochs
    scheduler = get_linear_schedule_with_warmup(
        optimizer,
        num_warmup_steps=int(total_steps * 0.1),
        num_training_steps=total_steps,
    )
    final_probabilities = None

    for epoch in range(1, args.epochs + 1):
        epoch_started = time.perf_counter()
        if epoch > 1:
            train_loader = make_training_loader(
                synthetic,
                train_rows,
                tokenizer,
                args,
                epoch_seed,
            )
        train_loss, _, _ = run_epoch(
            model,
            train_loader,
            optimizer,
            scheduler,
            device,
            pos_weight,
            training=True,
        )
        validation_loss = None
        if validation_loader is not None:
            validation_loss, final_probabilities, _ = run_epoch(
                model,
                validation_loader,
                optimizer,
                scheduler,
                device,
                pos_weight,
                training=False,
            )
            if epoch_callback is not None:
                epoch_callback(epoch, final_probabilities)
        message = (
            f"{fold_label} epoch {epoch}/{args.epochs}: "
            f"{time.perf_counter() - epoch_started:.1f}s, train loss {train_loss:.4f}"
        )
        if validation_loss is not None:
            message += f", validation loss {validation_loss:.4f}"
        print(message)
        epoch_seed += 1

    return model, tokenizer, final_probabilities, time.perf_counter() - fold_started


def cross_validation_splits(
    rows: pd.DataFrame,
    mode: str,
    seed: int,
    results_dir: Path = RESULTS_DIR,
) -> list[tuple[np.ndarray, np.ndarray]]:
    if mode == "group":
        return fold_splits(rows, results_dir)
    raise ValueError(f"Unsupported CV mode: {mode}")


def format_duration(seconds: float) -> str:
    seconds = max(0, int(round(seconds)))
    hours, remainder = divmod(seconds, 3600)
    minutes, seconds = divmod(remainder, 60)
    return f"{hours:02d}:{minutes:02d}:{seconds:02d}"


def save_oof_array(path: Path, row_ids: np.ndarray, probabilities: np.ndarray) -> None:
    values = np.column_stack((row_ids.astype(np.int64), probabilities.astype(float)))
    temporary_path = path.with_suffix(path.suffix + ".tmp")
    with temporary_path.open("wb") as file:
        np.save(file, values)
    os.replace(temporary_path, path)


def load_oof_array(path: Path, expected_row_ids: np.ndarray) -> np.ndarray:
    values = np.load(path, allow_pickle=False)
    if values.ndim != 2 or values.shape != (len(expected_row_ids), len(LABELS) + 1):
        raise ValueError(f"{path} has an unexpected shape.")
    if not np.array_equal(values[:, 0].astype(np.int64), expected_row_ids):
        raise ValueError(f"{path} contains unexpected development row ids.")
    return values[:, 1:]


def _write_json(path: Path, value: dict) -> None:
    temporary_path = path.with_suffix(path.suffix + ".tmp")
    with temporary_path.open("w", encoding="utf-8") as file:
        json.dump(value, file, indent=2)
        file.write("\n")
    os.replace(temporary_path, path)


def _cv_configuration(args: argparse.Namespace) -> dict:
    return {
        "model_name": args.model_name,
        "max_length": MAX_LENGTH,
        "epochs": args.epochs,
        "max_synthetic": args.max_synthetic,
        "batch_size": args.batch_size,
        "learning_rate": args.learning_rate,
        "real_sample_weight": REAL_WEIGHT,
        "synthetic_sample_weight": SYNTHETIC_WEIGHT,
        "loss": "BCEWithLogitsLoss",
        "pooling": "attention-mask mean",
    }


def _save_final_model(
    model: MeanPoolingModel,
    tokenizer,
    args: argparse.Namespace,
) -> None:
    model_dir = BASE_DIR / "checker_ft"
    model_dir.mkdir(parents=True, exist_ok=True)
    encoder_dir = model_dir / "encoder"
    encoder_dir.mkdir(parents=True, exist_ok=True)
    model.encoder.save_pretrained(encoder_dir)
    tokenizer.save_pretrained(model_dir)
    classifier_path = model_dir / "classifier.pt"
    temporary_path = classifier_path.with_suffix(".pt.tmp")
    torch.save(model.classifier.state_dict(), temporary_path)
    os.replace(temporary_path, classifier_path)
    _write_json(
        model_dir / "config.json",
        {
            "model_name": args.model_name,
            "label_order": LABELS,
            "max_length": MAX_LENGTH,
            "dropout": 0.1,
            "seed": args.seed,
            "epochs": args.epochs,
            "pooling": "attention-mask mean",
        },
    )
    print(f"Saved final fine-tuned model to {model_dir}")


def main() -> None:
    cpu_count = os.cpu_count()
    torch.set_num_threads(cpu_count if cpu_count is not None else 1)
    args = build_parser().parse_args()
    if args.epochs < 1:
        raise ValueError("--epochs must be at least 1.")
    if args.folds_to_run < 1 or args.folds_to_run > DEFAULT_FOLDS:
        raise ValueError(f"--folds-to-run must be between 1 and {DEFAULT_FOLDS}.")
    if args.max_synthetic < 0:
        raise ValueError("--max-synthetic cannot be negative.")
    if args.batch_size < 1:
        raise ValueError("--batch-size must be at least 1.")
    if args.learning_rate <= 0:
        raise ValueError("--learning-rate must be positive.")
    if not args.seeds:
        raise ValueError("Provide at least one seed with --seeds.")
    if args.cv_mode != "group":
        raise ValueError("This experiment uses the shared student GroupKFold only.")

    synthetic, real_and_hard = load_training_data()
    print(
        f"Loaded {len(synthetic)} synthetic rows and "
        f"{len(real_and_hard)} real/hard-case rows."
    )
    print(f"Model: {args.model_name}")

    if args.cv:
        RESULTS_DIR.mkdir(parents=True, exist_ok=True)
        manifest = get_or_create_folds(real_and_hard)
        split_list = fold_splits(real_and_hard)
        output_config = RESULTS_DIR / "ft_cv_config.json"
        requested_config = _cv_configuration(args)
        force_retrain = False
        if output_config.is_file():
            with output_config.open("r", encoding="utf-8") as file:
                previous_config = json.load(file)
            force_retrain = previous_config != requested_config
            if force_retrain:
                print("CV training settings changed; completed folds will be retrained.")
        _write_json(output_config, requested_config)

        jobs = [
            (seed, fold_id, train_indices, validation_indices)
            for seed in args.seeds
            for fold_id, (train_indices, validation_indices) in enumerate(
                split_list[: args.folds_to_run],
                start=1,
            )
        ]
        completed_count = 0
        elapsed_folds = []
        for seed in args.seeds:
            for fold_id, (train_indices, validation_indices) in enumerate(
                split_list[: args.folds_to_run],
                start=1,
            ):
                fold_label = f"seed {seed}, fold {fold_id}/{DEFAULT_FOLDS}"
                validation_row_ids = manifest.iloc[validation_indices][
                    "row_index"
                ].to_numpy(dtype=np.int64)
                final_path = RESULTS_DIR / f"ft_oof_seed{seed}_fold{fold_id}.npy"
                epoch_paths = [
                    RESULTS_DIR
                    / f"ft_oof_seed{seed}_fold{fold_id}_epoch{epoch}.npy"
                    for epoch in range(1, args.epochs + 1)
                ]

                if not force_retrain and final_path.is_file() and all(
                    path.is_file() for path in epoch_paths
                ):
                    load_oof_array(final_path, validation_row_ids)
                    for path in epoch_paths:
                        load_oof_array(path, validation_row_ids)
                    print(f"Skipping completed {fold_label}.")
                    completed_count += 1
                    continue

                print(f"\nStarting {fold_label}.")

                def save_epoch(epoch: int, probabilities: np.ndarray) -> None:
                    save_oof_array(
                        epoch_paths[epoch - 1],
                        validation_row_ids,
                        probabilities,
                    )

                model, _, final_probabilities, fold_seconds = train_model(
                    real_and_hard.iloc[train_indices].reset_index(drop=True),
                    real_and_hard.iloc[validation_indices].reset_index(drop=True),
                    synthetic,
                    args,
                    seed,
                    fold_label,
                    epoch_callback=save_epoch,
                )
                if final_probabilities is None:
                    raise RuntimeError(f"{fold_label} did not produce validation probabilities.")
                save_oof_array(final_path, validation_row_ids, final_probabilities)
                del model
                print(f"{fold_label} elapsed: {format_duration(fold_seconds)}")
                elapsed_folds.append(fold_seconds)
                completed_count += 1
                remaining = len(jobs) - completed_count
                average = sum(elapsed_folds) / len(elapsed_folds)
                print(
                    f"Estimated remaining CV time: "
                    f"{format_duration(average * remaining)} "
                    f"({remaining} fold(s) left)."
                )
        return

    model_dir = BASE_DIR / "checker_ft"
    expected_final_files = (
        model_dir / "config.json",
        model_dir / "classifier.pt",
        model_dir / "encoder" / "config.json",
        model_dir / "tokenizer_config.json",
    )
    if args.final and all(path.is_file() for path in expected_final_files):
        print(f"Skipping existing final model at {model_dir}.")
        return

    model, tokenizer, _, _ = train_model(
        real_and_hard,
        None,
        synthetic,
        args,
        args.seed,
        "training",
    )
    _save_final_model(model, tokenizer, args)


if __name__ == "__main__":
    main()
