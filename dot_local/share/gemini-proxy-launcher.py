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

# Upstream's /v1/models is a static gemini-3-* list this account doesn't offer
# (requests silently fall back to Google's default). Serve the account's real
# registry instead — captured via client.resolve_model(). Update if the
# subscription's model set changes.
config.list_public_models = lambda: [
    "gemini-neon",
    "gemini-4-hydrogen",
    "gemini-carbon",
    "gemini-auto",
]

import uvicorn  # noqa: E402

uvicorn.run("gemini_openai.server:app", host=config.HOST, port=config.PORT, log_level="info")
