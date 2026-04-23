module Github
  class RepositorySynchronizer
    STALE_AFTER = 12.hours

    def self.call(...)
      new(...).call
    end

    def initialize(repository_payload, client:, logger: Rails.logger, now: -> { Time.current })
      @repository_payload = repository_payload || {}
      @client = client
      @logger = logger
      @now = now
    end

    def call
      return if @repository_payload["id"].blank?

      repository = GithubRepository.find_or_initialize_by(github_id: @repository_payload["id"])
      repository.assign_attributes(
        full_name: @repository_payload["name"],
        api_url: @repository_payload["url"],
        raw_payload: repository.raw_payload.presence || @repository_payload
      )
      repository.save! if repository.new_record? || repository.changed?

      return repository unless should_refresh?(repository)

      response = @client.get_json(repository.api_url, etag: repository.etag)

      if response.not_modified?
        repository.update!(last_fetched_at: @now.call)
        @logger.info("github.repository.not_modified github_id=#{repository.github_id}")
        return repository
      end

      if response.success?
        payload = response.body
        repository.update!(
          full_name: payload["full_name"] || repository.full_name,
          api_url: payload["url"] || repository.api_url,
          html_url: payload["html_url"] || repository.html_url,
          description: payload["description"],
          private_repository: payload["private"],
          raw_payload: payload,
          etag: response.etag,
          last_fetched_at: @now.call
        )
        @logger.info("github.repository.refreshed github_id=#{repository.github_id}")
      else
        @logger.warn("github.repository.refresh_failed github_id=#{repository.github_id} status=#{response.status}")
      end

      repository
    rescue StandardError => error
      @logger.warn("github.repository.sync_error github_id=#{@repository_payload['id']} error=#{error.class}: #{error.message}")
      repository
    end

    private

    def should_refresh?(repository)
      repository.api_url.present? && (repository.last_fetched_at.blank? || repository.last_fetched_at < STALE_AFTER.ago)
    end
  end
end
