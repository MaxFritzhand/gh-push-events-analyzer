module Ingestion
  class RunGithubEvents
    EVENTS_URL = "https://api.github.com/events".freeze
    REQUIRED_PUSH_KEYS = %w[repository_id push_id ref head before].freeze

    ValidationError = Class.new(StandardError)

    def self.call(...)
      new(...).call
    end

    def initialize(client: Github::Client.new, logger: Rails.logger, now: -> { Time.current })
      @client = client
      @logger = logger
      @now = now
    end

    def call
      run = IngestionRun.create!(
        source: EVENTS_URL,
        status: "started",
        started_at: @now.call
      )

      previous_etag = latest_etag
      @logger.info("github.ingest.start source=#{EVENTS_URL} previous_etag=#{previous_etag || 'none'}")

      response = @client.get_json(EVENTS_URL, etag: previous_etag)
      assign_response_metadata!(run, response)

      if response.not_modified?
        run.update!(status: "no_changes", finished_at: @now.call)
        @logger.info("github.ingest.no_changes source=#{EVENTS_URL}")
        return true
      end

      if response.rate_limited?
        message = "GitHub rate limit reached; remaining=#{response.rate_limit_remaining}"
        run.update!(status: "rate_limited", finished_at: @now.call, last_error: message)
        @logger.warn("github.ingest.rate_limited reset_at=#{response.rate_limit_reset_at}")
        return false
      end

      unless response.success? && response.body.is_a?(Array)
        message = "Unexpected GitHub response status=#{response.status}"
        run.update!(status: "failed", finished_at: @now.call, last_error: message)
        @logger.error("github.ingest.failed #{message}")
        return false
      end

      counters = process_events(response.body)
      status = counters[:failed].zero? ? "succeeded" : "partial_success"

      run.update!(
        status: status,
        finished_at: @now.call,
        processed_events_count: counters[:processed],
        persisted_events_count: counters[:persisted],
        skipped_events_count: counters[:skipped],
        failed_events_count: counters[:failed]
      )

      @logger.info(
        "github.ingest.complete status=#{status} processed=#{counters[:processed]} " \
        "persisted=#{counters[:persisted]} skipped=#{counters[:skipped]} failed=#{counters[:failed]}"
      )
      true
    rescue StandardError => error
      if run&.persisted?
        run.update!(
          status: "failed",
          finished_at: @now.call,
          last_error: "#{error.class}: #{error.message}"
        )
      end

      @logger.error("github.ingest.crash error=#{error.class}: #{error.message}")
      false
    end

    private

    def latest_etag
      IngestionRun.where(source: EVENTS_URL).where.not(etag: [nil, ""]).order(created_at: :desc).pick(:etag)
    end

    def assign_response_metadata!(run, response)
      run.update!(
        response_status: response.status,
        etag: response.etag,
        poll_interval: response.poll_interval,
        rate_limit_limit: response.rate_limit_limit,
        rate_limit_remaining: response.rate_limit_remaining,
        rate_limit_reset_at: response.rate_limit_reset_at
      )
    end

    def process_events(events)
      counters = { processed: 0, persisted: 0, skipped: 0, failed: 0 }

      events.each do |event|
        counters[:processed] += 1

        if event["type"] != "PushEvent"
          counters[:skipped] += 1
          next
        end

        persist_push_event!(event)
        counters[:persisted] += 1
      rescue StandardError => error
        counters[:failed] += 1
        @logger.warn("github.ingest.event_failed github_event_id=#{event['id']} error=#{error.class}: #{error.message}")
      end

      counters
    end

    def persist_push_event!(event)
      validate_push_event!(event)

      actor = Github::ActorSynchronizer.call(event["actor"], client: @client, logger: @logger, now: @now)
      repository = Github::RepositorySynchronizer.call(event["repo"], client: @client, logger: @logger, now: @now)
      payload = event.fetch("payload")

      record = GithubPushEvent.find_or_initialize_by(github_event_id: event["id"])
      record.assign_attributes(
        event_type: event["type"],
        repository_identifier: payload["repository_id"],
        push_identifier: payload["push_id"],
        ref: payload["ref"],
        head: payload["head"],
        before: payload["before"],
        public_event: event["public"],
        occurred_at: event["created_at"],
        raw_payload: event,
        github_actor: actor,
        github_repository: repository
      )
      was_new = record.new_record?
      record.save! if was_new || record.changed?

      @logger.info("github.ingest.persisted github_event_id=#{record.github_event_id} action=#{was_new ? 'inserted' : 'upserted'}")
      record
    end

    def validate_push_event!(event)
      raise ValidationError, "Missing github event id" if event["id"].blank?
      raise ValidationError, "Expected PushEvent but received #{event['type']}" unless event["type"] == "PushEvent"

      payload = event["payload"]
      raise ValidationError, "Missing payload" unless payload.is_a?(Hash)

      missing_keys = REQUIRED_PUSH_KEYS.select { |key| payload[key].blank? }
      return if missing_keys.empty?

      raise ValidationError, "Missing required push fields: #{missing_keys.join(', ')}"
    end
  end
end
