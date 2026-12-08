"""Gemini web proxy launcher with Floorp jar support.

Upstream gemini_openai.config.get_full_jar() only reads Chrome stores and
returns {} when GEMINI_1PSID is set — so env-cookie deploys fall back to the
two-cookie init, which Google now rejects as UNAUTHENTICATED. We swap in a
getter that reads the Floorp jar JSON written by start-gemini-proxy
(GEMINI_JAR_JSON), then start the stock server unchanged.
"""

import json
import os

import gemini_openai.config as config


def _floorp_jar():
    raw = os.getenv("GEMINI_JAR_JSON")
    if not raw:
        return {}
    try:
        return json.loads(raw)
    except ValueError:
        return {}


config.get_full_jar = _floorp_jar  # gemini_pool resolves this at first request

# The account's real model registry, captured live against a fresh authenticated
# session (2026-12-08): gemini-neon, gemini-4-hydrogen and gemini-auto all
# generate; gemini-carbon does not exist. Upstream's static gemini-3-* list is
# not served here either. Update both this and _resolve_model if the
# subscription's model set changes.
_ACCOUNT_MODELS = ("gemini-neon", "gemini-4-hydrogen", "gemini-auto")

config.list_public_models = lambda: list(_ACCOUNT_MODELS)

# Upstream resolve_model() only knows gemini-3-*, so it coerced EVERY slug --
# including this account's real ones -- to DEFAULT_MODEL ("gemini-3-flash"),
# which the account does not have: gemini_pool._for_account then dropped it to
# None and Google silently served its own default. No request had ever actually
# selected a model (the journal showed "account has no model 'gemini-3-flash'"
# for each one). Resolve against the real set instead, and fall back to
# hydrogen for anything else (carbon, gemini-3-flash, gpt-* from OpenAI-SDK
# drop-in clients, ...), logging each fallback to the journal.
_FALLBACK_MODEL = "gemini-4-hydrogen"

# A stale or mistyped fallback would be rejected downstream by
# gemini_pool._for_account and degrade straight back to Google's own default --
# the exact silent failure this patch exists to remove. Fail at startup instead.
# Explicit raise, not assert: asserts are stripped under python -O.
if _FALLBACK_MODEL not in _ACCOUNT_MODELS:
    raise ValueError(
        f"_FALLBACK_MODEL {_FALLBACK_MODEL!r} must be one of {_ACCOUNT_MODELS}"
    )


def _resolve_model(name):
    if not name or not isinstance(name, str):
        return _FALLBACK_MODEL
    key = name.strip().lower()
    if key in _ACCOUNT_MODELS:
        return key
    print(
        f"[gemini] model {name!r} not offered by this account; using {_FALLBACK_MODEL}",
        flush=True,
    )
    return _FALLBACK_MODEL


config.resolve_model = _resolve_model

import uvicorn  # noqa: E402

uvicorn.run("gemini_openai.server:app", host=config.HOST, port=config.PORT, log_level="info")
