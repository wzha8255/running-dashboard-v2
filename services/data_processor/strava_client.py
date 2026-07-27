import logging
import os
import time
from typing import Optional

import httpx

logger = logging.getLogger(__name__)

STRAVA_TOKEN_URL = "https://www.strava.com/oauth/token"
STRAVA_API_BASE = "https://www.strava.com/api/v3"

# Module-level token cache — valid for the lifetime of this Cloud Run instance.
# Each instance refreshes independently; tokens expire every 6 hours.
_cached_token: Optional[str] = None
_token_expiry: float = 0.0


async def _get_access_token() -> str:
    """Return a valid Strava access token, refreshing if expired or missing."""
    global _cached_token, _token_expiry

    # Refresh 60s before expiry to avoid edge-case races
    if _cached_token and time.time() < _token_expiry - 60:
        return _cached_token

    logger.info("Refreshing Strava access token")
    async with httpx.AsyncClient() as client:
        resp = await client.post(
            STRAVA_TOKEN_URL,
            data={
                "client_id": os.environ["STRAVA_CLIENT_ID"],
                "client_secret": os.environ["STRAVA_CLIENT_SECRET"],
                "refresh_token": os.environ["STRAVA_REFRESH_TOKEN"],
                "grant_type": "refresh_token",
            },
            timeout=10,
        )
        resp.raise_for_status()
        token_data = resp.json()

    _cached_token = token_data["access_token"]
    _token_expiry = float(token_data["expires_at"])
    logger.info(f"Token refreshed, expires at {_token_expiry}")
    return _cached_token


def _map_activity(raw: dict) -> dict:
    """
    Map a Strava API activity object to our runs.json schema.

    Strava units:
      distance → metres     → we store km
      moving_time → seconds → we store mins
      total_elevation_gain → metres (same)
    """
    distance_m = raw.get("distance", 0)
    distance_km = round(distance_m / 1000, 2)
    moving_time_s = raw.get("moving_time", 0)
    duration_mins = round(moving_time_s / 60, 1)

    # Pace: min:ss per km
    if distance_km > 0:
        pace_s_per_km = moving_time_s / distance_km
        pace_min = int(pace_s_per_km // 60)
        pace_sec = int(pace_s_per_km % 60)
        pace = f"{pace_min}:{pace_sec:02d}"
    else:
        pace = "0:00"

    return {
        "id": raw["id"],
        "date": raw.get("start_date_local", "")[:10],  # YYYY-MM-DD from ISO string
        "name": raw.get("name", ""),
        "distance_km": distance_km,
        "duration_mins": duration_mins,
        "pace": pace,
        "elevation_gain_m": raw.get("total_elevation_gain", 0),
        "heart_rate_avg": raw.get("average_heartrate"),  # None if HR monitor not used
        "type": raw.get("type", "Run"),
    }


async def get_activity(activity_id: int) -> dict:
    """Fetch a single activity by ID from Strava and return mapped schema."""
    token = await _get_access_token()
    async with httpx.AsyncClient() as client:
        resp = await client.get(
            f"{STRAVA_API_BASE}/activities/{activity_id}",
            headers={"Authorization": f"Bearer {token}"},
            timeout=15,
        )
        resp.raise_for_status()
    return _map_activity(resp.json())


async def get_activities(
    after: Optional[int] = None,
    before: Optional[int] = None,
) -> list[dict]:
    """
    Fetch all activities in a time window via Strava's paginated list endpoint.
    Filters to Run-type activities only.

    after / before are Unix timestamps (int).
    """
    token = await _get_access_token()
    activities: list[dict] = []
    page = 1

    async with httpx.AsyncClient() as client:
        while True:
            params: dict = {"per_page": 100, "page": page}
            if after is not None:
                params["after"] = after
            if before is not None:
                params["before"] = before

            resp = await client.get(
                f"{STRAVA_API_BASE}/athlete/activities",
                headers={"Authorization": f"Bearer {token}"},
                params=params,
                timeout=30,
            )
            resp.raise_for_status()
            batch = resp.json()

            if not batch:
                break  # No more pages

            for a in batch:
                if a.get("type") == "Run":
                    activities.append(_map_activity(a))

            if len(batch) < 100:
                break  # Last page (partial)

            page += 1

    logger.info(f"Fetched {len(activities)} Run activities (page count: {page})")
    return activities
