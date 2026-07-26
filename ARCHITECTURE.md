# Running Dashboard v2.0.0 — Architecture Reference

## System Overview

A real-time Strava running dashboard built on GCP, served as a PWA on iPhone.
Data updates within ~2 minutes of finishing a run via event-driven webhooks.

---

## Full Architecture Diagram

```
┌─────────────────────────────────────────────────────────┐
│  REAL-TIME PATH                                         │
│                                                         │
│  Finish run → Strava fires webhook                      │
│                    ↓                                    │
│         Cloud Run 1: Webhook Receiver                   │
│         • validates the event                           │
│         • publishes to Pub/Sub                          │
│         • returns 200 in ~50ms (Strava happy)           │
│                    ↓                                    │
│         Pub/Sub Topic: strava-activity-events           │
│                    ↓                                    │
│         Cloud Run 2: Activity Processor                 │
│         • receives Pub/Sub push message                 │
│         • fetches full activity from Strava API         │
│         • upserts runs.json in GCS                      │
│                                                         │
└─────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────┐
│  BATCH FALLBACK PATHS                                   │
│                                                         │
│  Cloud Scheduler (8am weekdays)                         │
│         ↓  POST /batch?mode=incremental                 │
│  Cloud Scheduler (Sunday 11pm)                          │
│         ↓  POST /batch?mode=full                        │
│                    ↓                                    │
│         Cloud Run 2: Activity Processor                 │
│         (same service, different endpoint)              │
│                    ↓                                    │
│         GCS bucket → runs.json updated                  │
│                    ↓                                    │
│         Vercel serves updated dashboard (reads GCS)     │
└─────────────────────────────────────────────────────────┘
```

---

## GCP Components

| Component | GCP Service | Purpose |
|---|---|---|
| Webhook Receiver | Cloud Run | Receive Strava POST, validate, publish to Pub/Sub |
| Pub/Sub Topic | Cloud Pub/Sub | `strava-activity-events` — decouples receipt from processing |
| Activity Processor | Cloud Run | Subscribe to Pub/Sub + handle batch triggers |
| Daily scheduler | Cloud Scheduler | Triggers incremental fetch at 8am weekdays |
| Weekly scheduler | Cloud Scheduler | Triggers full refresh Sunday 11pm |
| Data store | Cloud Storage (GCS) | Stores `runs.json` — single source of truth |
| Dashboard | Vercel | Serves the PWA to iPhone (fetches runs.json from GCS) |
| Credentials | Secret Manager | Strava tokens, service account keys |

---

## Cloud Run Services

### Service 1 — `strava-webhook-receiver`

**Framework:** FastAPI + Uvicorn (async ASGI)

**Purpose:** Receive Strava webhook events and immediately forward to Pub/Sub. Returns 200 in ~50ms.

**Endpoints:**
- `GET /webhook` — Strava validation challenge (one-time setup)
- `POST /webhook` — Incoming activity event → publish to Pub/Sub → return 200

**Design principle:** This service does NO processing. Its only job is to validate and forward. Strava requires a response within 2 seconds — keeping this service lean guarantees that. FastAPI's async request handling ensures the Pub/Sub publish never blocks the response.

**Environment variables:**
- `WEBHOOK_VERIFY_TOKEN` — secret string used to validate Strava's challenge
- `STRAVA_ATHLETE_ID` — your Strava athlete ID (filter out other athletes' events)
- `PUBSUB_TOPIC_ID` — Pub/Sub topic to publish to
- `GCP_PROJECT_ID` — GCP project ID

---

### Service 2 — `strava-data-processor`

**Framework:** FastAPI + Uvicorn (async ASGI)

**Purpose:** Process activity data from both real-time (Pub/Sub) and batch (Cloud Scheduler) triggers.

**Endpoints:**
- `POST /process` — Pub/Sub push subscription handler (single activity, real-time)
- `POST /batch` — Cloud Scheduler trigger (`?mode=incremental` or `?mode=full`)

**Design principle:** Both endpoints share the same core logic — fetch from Strava API, download `runs.json` from GCS, upsert by `activity_id`, upload back. The trigger and scope differ, but the data operation is identical. FastAPI's async I/O is well-suited here since both endpoints spend most of their time waiting on network calls (Strava API + GCS). Pydantic models validate the Pub/Sub message shape at the boundary.

**Environment variables:**
- `STRAVA_CLIENT_ID`
- `STRAVA_CLIENT_SECRET`
- `STRAVA_REFRESH_TOKEN`
- `GCS_BUCKET_NAME`
- `GCP_PROJECT_ID`

---

## Project File Structure

```
running_dashboard_v2.0.0/
├── terraform/
│   │
│   │   — Phase 1: Foundation —
│   ├── versions.tf          ← Terraform + provider version pins
│   ├── variables.tf         ← project_id, region, Strava secrets
│   ├── main.tf              ← provider config + GCP APIs enabled
│   ├── storage.tf           ← GCS bucket (CORS, versioning, public read)
│   ├── secrets.tf           ← Secret Manager for Strava credentials
│   ├── firebase.tf          ← Firebase project + Hosting site
│   ├── iam.tf               ← Cloud Run service account + IAM
│   ├── outputs.tf           ← bucket URL, Firebase URL, SA email
│   │
│   │   — Phase 5: Services —
│   ├── cloudrun.tf          ← Both Cloud Run services (webhook-receiver + data-processor)
│   ├── pubsub.tf            ← Pub/Sub topic + push subscription to data-processor
│   └── scheduler.tf         ← Cloud Scheduler jobs (incremental 8am weekdays + full Sunday 11pm)
├── services/
│   ├── webhook_receiver/
│   │   ├── main.py          ← FastAPI app: GET + POST /webhook
│   │   ├── Dockerfile
│   │   └── requirements.txt
│   └── data_processor/
│       ├── main.py          ← FastAPI app: /process + /batch
│       ├── models.py        ← Pydantic models for Pub/Sub message validation
│       ├── strava_client.py ← Strava API + token refresh (async)
│       ├── gcs_client.py    ← GCS read/write for runs.json (async)
│       ├── Dockerfile
│       └── requirements.txt
├── dashboard/
│   ├── dashboard.html       ← loads runs.json dynamically via fetch()
│   ├── manifest.json        ← PWA identity: name, icon, display mode
│   ├── sw.js                ← service worker: shell cached, data always fresh
│   ├── vercel.json          ← cache headers per file type + root rewrite
│   └── icons/
├── scripts/
│   └── fetch_runs.py        ← local dev / manual refresh script
├── ARCHITECTURE.md          ← this file
└── .gitignore
```

---

## Data Flow — runs.json

`runs.json` is the single source of truth for all run data. It lives in GCS.

### Schema (one object per activity)
```json
[
  {
    "id": 12345678,
    "date": "2026-04-28",
    "name": "Morning Run",
    "distance_km": 8.2,
    "duration_mins": 42,
    "pace": "5:07",
    "elevation_gain_m": 85,
    "heart_rate_avg": 158,
    "type": "Run"
  }
]
```

### Upsert logic (always by `id`)
```python
def upsert_activity(runs: list, new_activity: dict) -> list:
    for i, run in enumerate(runs):
        if run["id"] == new_activity["id"]:
            runs[i] = new_activity  # update existing
            return sorted(runs, key=lambda x: x["date"], reverse=True)
    runs.append(new_activity)       # insert new
    return sorted(runs, key=lambda x: x["date"], reverse=True)
```

**Why upsert by ID?** Idempotent. You can re-process the same event twice, run a batch that overlaps with a webhook, or replay failed messages — the result is always correct.

---

## Data Scenarios

| Trigger | Scope | Purpose |
|---|---|---|
| Strava webhook | Single activity by ID | Real-time update, ~2 min after run |
| Cloud Scheduler 8am weekdays | Last 14 days | Catch any missed webhook events |
| Cloud Scheduler Sunday 11pm | Last 12 months | Full data integrity reset |
| Manual (`fetch_runs.py --mode full`) | Last 12 months | Dev / repair |

---

## Why Pub/Sub Between the Two Cloud Run Services

Strava's webhook system expects a response within **2 seconds**. Fetching the full activity from Strava API + writing to GCS can take 2-5 seconds on its own.

Without Pub/Sub → risk of timeout → Strava marks as failed → retries → duplicate processing.

With Pub/Sub:
1. Receiver returns 200 in ~50ms. Strava is satisfied.
2. Pub/Sub queues the message. Processor takes as long as needed.
3. If processor fails → Pub/Sub auto-retries with exponential backoff.
4. Messages survive brief Cloud Run cold starts.
5. Future: add more subscribers (push notification, analytics) with zero changes to the receiver.

This is the standard pattern for reliable event-driven pipelines at Google scale.

---

## Dashboard Hosting — Vercel

The dashboard (`dashboard.html`) is a static PWA deployed to Vercel. GCP organisation policies blocked Firebase Hosting — Vercel provides equivalent CDN, HTTPS, and service worker support with zero extra GCP configuration.

The dashboard fetches `runs.json` directly from the GCS bucket (public read + CORS already configured in `terraform/storage.tf`). Vercel only serves the static files; all data lives in GCS.

**One-time setup:**
```bash
# Install Vercel CLI (once)
npm install -g vercel

# Deploy (run from dashboard/ directory)
cd ~/projects/running-dashboard-v2/dashboard
vercel --prod
```

Vercel will ask to link to a project — create a new one called `running-dashboard-v2`. After the first deploy, your dashboard is live at `https://running-dashboard-v2.vercel.app`.

**To redeploy after updating dashboard.html:**
```bash
cd ~/projects/running-dashboard-v2/dashboard
vercel --prod
```

**DATA_URL in dashboard.html** must point to the GCS bucket:
```
https://storage.googleapis.com/christine-dev-running-dashboard/runs.json
```

---

## Implementation Phases

| Phase | What gets built | Status |
|---|---|---|
| 1 — Foundation | Terraform infra (GCS, Secret Manager, IAM) + Vercel hosting config | ✅ Done |
| 2 — Webhook Receiver | Cloud Run service 1: validate + Pub/Sub publish | ⏳ Next |
| 3 — Activity Processor | Cloud Run service 2: Pub/Sub subscribe + Strava fetch + GCS upsert | ⏳ Pending |
| 4 — Cloud Scheduler | Replace Mac cron with Cloud Scheduler (incremental + full refresh) | ⏳ Pending |
| 5 — Terraform for services | Add Cloud Run + Pub/Sub + Cloud Scheduler to Terraform | ⏳ Pending |
| 6 — Polish | Monitoring alerts, dead-letter queue, error handling | ⏳ Pending |

---

## Key Design Principles

1. **Idempotency** — every operation is safe to retry. Upsert by ID, never blind overwrite.
2. **Decoupling** — receiver and processor are independent. One can fail without affecting the other.
3. **Least privilege** — Cloud Run service account has only the permissions it needs (Secret Manager accessor + GCS object admin).
4. **Infrastructure as code** — all GCP resources managed by Terraform. No manual console clicks.
5. **Observability** — all Cloud Run services log to Cloud Logging. Cloud Scheduler failures alert via Cloud Monitoring.
6. **Fallback** — real-time webhook is primary, batch cron is always the safety net.
