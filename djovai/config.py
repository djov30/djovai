from __future__ import annotations

import os
from pathlib import Path

import yaml
from dotenv import load_dotenv

DJOVAI_HOME = Path(os.environ.get("DJOVAI_HOME", Path.home() / ".djovai"))
_CONFIG_PATH = DJOVAI_HOME / "config.yaml"
_ENV_PATH = DJOVAI_HOME / ".env"


def load() -> dict:
    load_dotenv(_ENV_PATH, override=False)
    load_dotenv(override=False)  # also pick up local .env

    cfg: dict = {}
    if _CONFIG_PATH.exists():
        with open(_CONFIG_PATH) as f:
            cfg = yaml.safe_load(f) or {}

    # env vars override config file
    cfg.setdefault("model", os.environ.get("DJOVAI_MODEL", "claude-sonnet-4-6"))
    cfg.setdefault("max_tokens", 8096)
    cfg.setdefault("temperature", 1.0)
    cfg["api_key"] = os.environ.get("ANTHROPIC_API_KEY", "")
    return cfg
