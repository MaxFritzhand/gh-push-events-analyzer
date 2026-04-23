module Github
  class ActorSynchronizer
    STALE_AFTER = 12.hours

    def self.call(...)
      new(...).call
    end

    def initialize(actor_payload, client:, logger: Rails.logger, now: -> { Time.current })
      @actor_payload = actor_payload || {}
      @client = client
      @logger = logger
      @now = now
    end

    def call
      return if @actor_payload["id"].blank?

      actor = GithubActor.find_or_initialize_by(github_id: @actor_payload["id"])
      actor.assign_attributes(
        login: @actor_payload["login"],
        display_login: @actor_payload["display_login"],
        api_url: @actor_payload["url"],
        avatar_url: @actor_payload["avatar_url"],
        raw_payload: actor.raw_payload.presence || @actor_payload
      )
      actor.save! if actor.new_record? || actor.changed?

      return actor unless should_refresh?(actor)

      response = @client.get_json(actor.api_url, etag: actor.etag)

      if response.not_modified?
        actor.update!(last_fetched_at: @now.call)
        @logger.info("github.actor.not_modified github_id=#{actor.github_id}")
        return actor
      end

      if response.success?
        payload = response.body
        actor.update!(
          login: payload["login"] || actor.login,
          display_login: payload["login"] || actor.display_login,
          api_url: payload["url"] || actor.api_url,
          avatar_url: payload["avatar_url"] || actor.avatar_url,
          raw_payload: payload,
          etag: response.etag,
          last_fetched_at: @now.call
        )
        @logger.info("github.actor.refreshed github_id=#{actor.github_id}")
      else
        @logger.warn("github.actor.refresh_failed github_id=#{actor.github_id} status=#{response.status}")
      end

      actor
    rescue StandardError => error
      @logger.warn("github.actor.sync_error github_id=#{@actor_payload['id']} error=#{error.class}: #{error.message}")
      actor
    end

    private

    def should_refresh?(actor)
      actor.api_url.present? && (actor.last_fetched_at.blank? || actor.last_fetched_at < STALE_AFTER.ago)
    end
  end
end
