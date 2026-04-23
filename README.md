# StrongMind GitHub Push Ingestion Exercise

This project is a Rails API-only service that ingests GitHub public `PushEvent` activity, stores raw plus structured push data in PostgreSQL, enriches actor and repository records, and records ingest run metadata for observability and restart safety.

## What It Does

- Polls `https://api.github.com/events` without authentication.
- Processes only `PushEvent` items.
- Persists raw event payloads in `jsonb`.
- Persists queryable push fields: repository identifier, push identifier, ref, head, and before.
- Enriches actor and repository records using URLs included in the event payload.
- Reuses stored `ETag` values and cached enrichments to avoid wasteful polling and fan-out.
- Tracks each ingest attempt in `ingestion_runs` with response and rate-limit metadata.

## Start The System

```bash
docker compose up --build
```

This starts:

- `db`: PostgreSQL 16
- `app`: Rails API on [http://localhost:3000/up](http://localhost:3000/up)

## Run Ingestion

```bash
docker compose run --rm ingest
```

The ingest command performs a bounded poll cycle and exits after:

- persisting the current batch of `PushEvent` records
- recording a clean `304 Not Modified` run
- or failing predictably after bounded retries / an unrecoverable upstream response

## Run Tests

```bash
docker compose run --rm test
```

## How To Verify It’s Working

### Logs to Expect

Watch logs with:

```bash
docker compose logs -f app
```

For ingestion runs, the primary logs are printed directly by:

```bash
docker compose run --rm ingest
```

If you want to inspect a retained ingest container instead, run the same command without `--rm`.

Typical ingestion messages include:

- `github.ingest.start`
- `github.ingest.persisted`
- `github.actor.refreshed`
- `github.repository.refreshed`
- `github.ingest.no_changes`
- `github.ingest.complete`

### Database Checks

Open psql:

```bash
docker compose exec db psql -U postgres -d strongmind_development
```

Useful queries:

```sql
SELECT id, status, response_status, processed_events_count, persisted_events_count,
       skipped_events_count, failed_events_count, rate_limit_remaining, etag
FROM ingestion_runs
ORDER BY created_at DESC
LIMIT 5;

SELECT github_event_id, repository_identifier, push_identifier, ref, head, before, occurred_at
FROM github_push_events
ORDER BY occurred_at DESC
LIMIT 10;

SELECT github_id, login, last_fetched_at
FROM github_actors
ORDER BY updated_at DESC
LIMIT 10;

SELECT github_id, full_name, last_fetched_at
FROM github_repositories
ORDER BY updated_at DESC
LIMIT 10;
```

### How Long Results Should Take

- App health should respond immediately after `docker compose up --build`.
- A normal ingest run should start writing rows within a few seconds after `docker compose run --rm ingest`.
- If GitHub returns `304 Not Modified`, you should still see a new `ingestion_runs` row with `status = 'no_changes'`.

## Data Model Summary

- `github_push_events`
  - durable system of record for raw push events
  - includes structured columns for the fields required by the exercise
- `github_actors`
  - cached actor enrichment data keyed by GitHub actor id
- `github_repositories`
  - cached repository enrichment data keyed by GitHub repository id
- `ingestion_runs`
  - observability table for ingest attempts, headers, counters, and failures

## Troubleshooting

- If `docker compose` cannot connect to Docker, start Docker Desktop and retry.
- If `ingest` exits with a rate-limit error, inspect the latest `ingestion_runs` row for `rate_limit_reset_at` and rerun after reset.
- If the database was left in a bad local state during testing, reset it with:

```bash
docker compose down -v
docker compose up --build
```
