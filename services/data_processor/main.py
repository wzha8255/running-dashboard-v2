import logging
from datetime import datetime, timedelta

from fastapi import FastAPI, HTTPException, Query

from gcs_client import read_runs, upsert_activity, write_runs
from models import PubSubEnvelope
from strava_client import get_activities, get_activity

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = FastAPI(title="Strava Data Processor")


@app.post("/process")
async def process_activity(envelope: PubSubEnvelope):
    """
    Handle a single activity event from Pub/Sub push subscription.

    Pub/Sub delivery contract:
      - Return 200 → message ACKed (won't be redelivered)
      - Return non-200 or timeout → message NACKed → Pub/Sub retries
        with exponential backoff (10s → 20s → 40s ...)

    We ACK malformed messages intentionally to avoid an infinite retry
    loop on data we can never process.
    """
    try:
        event = envelope.decode_data()
    except Exception as exc:
        logger.error(f"Malformed Pub/Sub payload: {exc}")
        return {"status": "ignored", "reason": "malformed message"}

    activity_id = event.get("object_id")
    if not activity_id:
        logger.error(f"Missing object_id in event: {event}")
        return {"status": "ignored", "reason": "missing object_id"}

    logger.info(f"Processing activity {activity_id}")
    activity = await get_activity(int(activity_id))

    runs = read_runs()
    runs = upsert_activity(runs, activity)
    write_runs(runs)

    logger.info(f"Activity {activity_id} upserted — {len(runs)} total runs")
    return {"status": "ok", "activity_id": activity_id, "total_runs": len(runs)}


@app.post("/batch")
async def batch_process(mode: str = Query(default="incremental")):
    """
    Fetch and upsert a batch of activities from Strava.

    mode=incremental  → activities from the last 14 days
                        (Cloud Scheduler: 8am weekdays)
    mode=full         → activities from the last 12 months
                        (Cloud Scheduler: Sunday 11pm)

    Both modes use upsert — safe to re-run, no duplicates.
    """
    if mode not in ("incremental", "full"):
        raise HTTPException(
            status_code=400,
            detail="mode must be 'incremental' or 'full'",
        )

    now = datetime.utcnow()
    days_back = 14 if mode == "incremental" else 365
    after = int((now - timedelta(days=days_back)).timestamp())

    logger.info(f"Batch {mode}: fetching activities from last {days_back} days")
    activities = await get_activities(after=after)

    runs = read_runs()
    for activity in activities:
        runs = upsert_activity(runs, activity)
    write_runs(runs)

    logger.info(f"Batch complete — fetched {len(activities)}, total {len(runs)} runs")
    return {
        "status": "ok",
        "mode": mode,
        "fetched": len(activities),
        "total_runs": len(runs),
    }


@app.get("/health")
async def health():
    """Cloud Run health check endpoint."""
    return {"status": "healthy"}
