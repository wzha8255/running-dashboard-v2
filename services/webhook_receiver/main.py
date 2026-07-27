import json
import logging
import os

from fastapi import FastAPI, HTTPException, Query, Request
from google.cloud import pubsub_v1

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = FastAPI(title="Strava Webhook Receiver")

WEBHOOK_VERIFY_TOKEN = os.environ["WEBHOOK_VERIFY_TOKEN"]
STRAVA_ATHLETE_ID = int(os.environ["STRAVA_ATHLETE_ID"])
PUBSUB_TOPIC_ID = os.environ["PUBSUB_TOPIC_ID"]
GCP_PROJECT_ID = os.environ["GCP_PROJECT_ID"]

publisher = pubsub_v1.PublisherClient()
topic_path = publisher.topic_path(GCP_PROJECT_ID, PUBSUB_TOPIC_ID)


@app.get("/webhook")
async def validate_webhook(
    hub_mode: str = Query(alias="hub.mode"),
    hub_verify_token: str = Query(alias="hub.verify_token"),
    hub_challenge: str = Query(alias="hub.challenge"),
):
    """
    Strava one-time subscription validation challenge.
    Strava sends GET /webhook?hub.mode=subscribe&hub.verify_token=...&hub.challenge=...
    We must echo back hub.challenge if the token matches.
    """
    if hub_mode == "subscribe" and hub_verify_token == WEBHOOK_VERIFY_TOKEN:
        logger.info("Webhook validation challenge passed")
        return {"hub.challenge": hub_challenge}
    raise HTTPException(status_code=403, detail="Verification failed")


@app.post("/webhook")
async def receive_webhook(request: Request):
    """
    Receive Strava activity event, publish to Pub/Sub, return 200 in ~50ms.

    Strava requires a response within 2 seconds — this service does NO
    processing. It validates the event and hands off to Pub/Sub immediately.

    Strava retries on non-200 responses, so always return 200 even for
    events we're ignoring (wrong athlete, wrong event type).
    """
    body = await request.json()

    object_type = body.get("object_type")
    owner_id = body.get("owner_id")
    object_id = body.get("object_id")
    aspect_type = body.get("aspect_type")  # create | update | delete

    # Only process activity create/update events for our athlete
    if owner_id != STRAVA_ATHLETE_ID:
        logger.info(f"Ignoring event: owner_id {owner_id} != {STRAVA_ATHLETE_ID}")
        return {"status": "ignored"}

    if object_type != "activity":
        logger.info(f"Ignoring non-activity event: object_type={object_type}")
        return {"status": "ignored"}

    if aspect_type not in ("create", "update"):
        logger.info(f"Ignoring aspect_type={aspect_type} for activity {object_id}")
        return {"status": "ignored"}

    # Publish to Pub/Sub — fire and forget, result() makes it synchronous enough
    # that we know the message was accepted before returning 200 to Strava.
    message_data = json.dumps(body).encode("utf-8")
    future = publisher.publish(topic_path, message_data)
    message_id = future.result(timeout=5)
    logger.info(f"Published activity {object_id} (aspect={aspect_type}) → Pub/Sub {message_id}")

    return {"status": "ok"}


@app.get("/health")
async def health():
    """Cloud Run health check endpoint."""
    return {"status": "healthy"}
