import json
from pathlib import Path

import numpy as np
import torch
from transformers import AutoModel, AutoTokenizer

from checker_features import LABELS, MODEL_NAME
from suggestions import normalize_text


class MeanPoolingModel(torch.nn.Module):
    def __init__(
        self,
        encoder: torch.nn.Module,
        num_labels: int = len(LABELS),
        dropout: float = 0.1,
    ) -> None:
        super().__init__()
        self.encoder = encoder
        self.dropout = torch.nn.Dropout(dropout)
        self.classifier = torch.nn.Linear(
            int(encoder.config.hidden_size),
            num_labels,
        )

    def forward(
        self,
        input_ids: torch.Tensor,
        attention_mask: torch.Tensor,
    ) -> torch.Tensor:
        output = self.encoder(
            input_ids=input_ids,
            attention_mask=attention_mask,
        )
        token_embeddings = output.last_hidden_state
        mask = attention_mask.unsqueeze(-1).to(token_embeddings.dtype)
        pooled = (token_embeddings * mask).sum(dim=1) / mask.sum(dim=1).clamp(min=1)
        return self.classifier(self.dropout(pooled))


class FineTunedChecker:
    def __init__(self, model_dir: str | Path | None = None) -> None:
        self.model_dir = Path(model_dir) if model_dir else Path(__file__).parent / "checker_ft"
        config_path = self.model_dir / "config.json"
        if not config_path.is_file():
            raise FileNotFoundError(f"Fine-tuned model config not found: {config_path}")
        with config_path.open("r", encoding="utf-8") as file:
            config = json.load(file)
        if config.get("label_order") != LABELS:
            raise ValueError(f"{config_path} has an incompatible label order.")

        self.max_length = int(config.get("max_length", 256))
        self.model_name = config.get("model_name", MODEL_NAME)
        self.batch_size = int(config.get("inference_batch_size", 16))
        self.thresholds = np.full(len(LABELS), 0.5, dtype=float)
        thresholds_path = self.model_dir / "thresholds.json"
        if thresholds_path.is_file():
            with thresholds_path.open("r", encoding="utf-8") as file:
                threshold_config = json.load(file)
            if threshold_config.get("label_order") != LABELS:
                raise ValueError(
                    f"{thresholds_path} has an incompatible label order."
                )
            values = np.asarray(threshold_config["thresholds"], dtype=float)
            if values.shape != (len(LABELS),) or not np.isfinite(values).all():
                raise ValueError(f"{thresholds_path} must contain four finite thresholds.")
            if np.any((values < 0) | (values > 1)):
                raise ValueError(f"{thresholds_path} thresholds must be between 0 and 1.")
            self.thresholds = values

        self.tokenizer = AutoTokenizer.from_pretrained(
            self.model_dir,
            local_files_only=True,
        )
        encoder = AutoModel.from_pretrained(
            self.model_dir / "encoder",
            local_files_only=True,
        )
        self.model = MeanPoolingModel(
            encoder,
            num_labels=len(LABELS),
            dropout=float(config.get("dropout", 0.1)),
        )
        classifier_path = self.model_dir / "classifier.pt"
        self.model.classifier.load_state_dict(
            torch.load(classifier_path, map_location="cpu", weights_only=True)
        )
        self.model.eval()

    def predict_proba(self, texts: list[str]) -> np.ndarray:
        normalized = [normalize_text(text) for text in texts]
        if not normalized:
            return np.empty((0, len(LABELS)), dtype=np.float32)

        probabilities = []
        with torch.inference_mode():
            for start in range(0, len(normalized), self.batch_size):
                batch_texts = normalized[start : start + self.batch_size]
                batch = self.tokenizer(
                    batch_texts,
                    truncation=True,
                    max_length=self.max_length,
                    padding="longest",
                    return_tensors="pt",
                )
                logits = self.model(
                    input_ids=batch["input_ids"],
                    attention_mask=batch["attention_mask"],
                )
                probabilities.append(torch.sigmoid(logits).numpy())
        return np.vstack(probabilities)

    def predict(self, texts: list[str]) -> np.ndarray:
        return (self.predict_proba(texts) >= self.thresholds).astype(int)
