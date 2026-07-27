import json
import logging
import os

from google.cloud import storage

logger = logging.getLogger(__name__)

BUCKET_NAME = os.environ["GCS_BUCKET_NAME"]
RUNS_BLOB_NAME = "runs.json"

_client = storage.Client()


def _blob():
    return _client.bucket(BUCKET_NAME).blob(RUNS_BLOB_NAME)


def read_runs() -> list[dict]:
    """
    Download and parse runs.json from GCS.
    Returns an empty list if the file doesn't exist yet (first run).
    """
    blob = _blob()
    if not blob.exists():
        logger.info("runs.json not found in GCS — starting with empty list")
        return []
    data = blob.download_as_text(encoding="utf-8")
    runs = json.loads(data)
    logger.info(f"Downloaded runs.json: {len(runs)} activities")
    return runs


def write_runs(runs: list[dict]) -> None:
    """Serialise and upload runs.json to GCS with public cache headers."""
    blob = _blob()
    blob.upload_from_string(
        json.dumps(runs, indent=2, ensure_ascii=False),
        content_type="application/json",
    )
    logger.info(f"Uploaded runs.json: {len(runs)} activities")


def upsert_activity(runs: list[dict], activity: dict) -> list[dict]:
    """
    Insert or update an activity in the runs list (matched by id).
    Returns the list sorted newest-first by date.

    Idempotent — safe to call with the same activity multiple times.
    """
    for i, run in enumerate(runs):
        if run["id"] == activity["id"]:
            runs[i] = activity
            break
    else:
        runs.append(activity)

    return sorted(runs, key=lambda x: x["date"], reverse=True)
