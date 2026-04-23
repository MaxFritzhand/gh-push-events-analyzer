# Design Brief

## Problem Understanding

The exercise asks for an internal service that can ingest GitHub public push activity reliably enough to support later analysis. The important part is not just collecting raw API payloads, but doing it in a way that remains understandable and predictable under normal conditions, repeated runs, malformed data, and GitHub rate limits. The system therefore needs durable storage, idempotent writes, explicit logging, and a bounded ingest model that reviewers can run easily from a clean checkout.

## Proposed Architecture

The solution is a Rails API-only application backed by PostgreSQL and packaged with Docker Compose. PostgreSQL is the only durable store. A bounded rake task, `github:ingest`, polls `https://api.github.com/events`, filters for `PushEvent`, and persists each event in `github_push_events`. The same task also enriches `github_actors` and `github_repositories` by following the actor and repository URLs already present in the GitHub event payload.

Every ingest attempt writes an `ingestion_runs` row. That row captures the response status, `ETag`, `X-Poll-Interval`, `X-RateLimit-*` values, event counters, and any terminal error. This gives the operator a direct record of what the job did without relying on logs alone.

## Data Modeling Choices

`github_push_events` stores both raw event JSON and structured columns. Raw JSONB is retained for auditability and future debugging. Structured columns make the core fields queryable without reparsing JSON for every analysis query. The required exercise fields are stored directly as scalar columns: repository identifier, push identifier, ref, head, and before.

Actors and repositories are modeled separately to support enrichment reuse. A single contributor or repository can appear across many events, so normalizing them reduces repeated fetches and gives a better foundation for future analysis.

## Rate Limits, Durability, and Resilience

The GitHub public events API is unauthenticated, so the service behaves conservatively:

- It persists the last observed `ETag` and sends `If-None-Match` on later runs.
- It records and logs `X-Poll-Interval` and rate-limit headers.
- It uses bounded retries with backoff for transient upstream failures.
- It treats `304 Not Modified` as a successful no-op ingest.
- It recognizes rate-limit exhaustion and exits predictably rather than looping.

For restart safety, push events are upserted by unique GitHub event id, while actor and repository rows are keyed by their GitHub ids. Re-running ingestion therefore does not duplicate previously persisted data.

Malformed events are handled per record. A bad payload increments failure counters and is logged, but does not abort the whole batch. This keeps the service resilient while still surfacing bad data clearly.

## Tradeoffs and Intentional Omissions

I intentionally chose a repeatable one-shot ingest command rather than a permanently running poller. That keeps reviewer commands simple, still satisfies the “repeatable or continuous” requirement, and avoids introducing extra lifecycle complexity for a take-home submission.

I also kept the runtime architecture to Rails plus PostgreSQL only. I did not add Redis, background queues, object storage, or a reporting/query API. Those could be reasonable next steps, but they are not necessary to satisfy the exercise’s core value: predictable ingestion with durable storage, enrichment, observability, and clear tradeoff reasoning.
