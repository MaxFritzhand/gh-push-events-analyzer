require "json"
require "net/http"
require "uri"

module Github
  class Client
    API_VERSION = "2022-11-28".freeze
    ACCEPT_HEADER = "application/vnd.github+json".freeze
    USER_AGENT = "strongmind-coding-exercise".freeze
    RETRYABLE_STATUSES = [429, 500, 502, 503, 504].freeze
    NETWORK_ERRORS = [
      Errno::ECONNRESET,
      Errno::ETIMEDOUT,
      Net::OpenTimeout,
      Net::ReadTimeout,
      SocketError,
      Timeout::Error
    ].freeze

    Response = Struct.new(:status, :body, :headers, keyword_init: true) do
      def success?
        status.between?(200, 299)
      end

      def not_modified?
        status == 304
      end

      def retryable?
        RETRYABLE_STATUSES.include?(status)
      end

      def rate_limited?
        (status == 403 || status == 429) && rate_limit_remaining.to_i.zero?
      end

      def etag
        headers["etag"]
      end

      def poll_interval
        headers["x-poll-interval"]&.to_i
      end

      def rate_limit_limit
        headers["x-ratelimit-limit"]&.to_i
      end

      def rate_limit_remaining
        headers["x-ratelimit-remaining"]&.to_i
      end

      def rate_limit_reset_at
        value = headers["x-ratelimit-reset"]
        return if value.blank?

        Time.zone.at(value.to_i)
      end
    end

    def initialize(logger: Rails.logger, sleeper: Kernel.method(:sleep), retries: 2, open_timeout: 5, read_timeout: 10)
      @logger = logger
      @sleeper = sleeper
      @retries = retries
      @open_timeout = open_timeout
      @read_timeout = read_timeout
    end

    def get_json(url, etag: nil)
      attempts = 0

      loop do
        attempts += 1

        begin
          response = perform_get(url, etag: etag)
        rescue *NETWORK_ERRORS => error
          if attempts <= @retries
            backoff = attempts
            @logger.warn("github.http.retry error=#{error.class} url=#{url} attempt=#{attempts} backoff_seconds=#{backoff}")
            @sleeper.call(backoff)
            next
          end

          raise error
        end

        return response if response.rate_limited?

        if response.retryable? && attempts <= @retries
          backoff = attempts
          @logger.warn("github.http.retry status=#{response.status} url=#{url} attempt=#{attempts} backoff_seconds=#{backoff}")
          @sleeper.call(backoff)
          next
        end

        return response
      end
    end

    private

    def perform_get(url, etag:)
      uri = URI.parse(url)
      request = Net::HTTP::Get.new(uri)
      request["Accept"] = ACCEPT_HEADER
      request["X-GitHub-Api-Version"] = API_VERSION
      request["User-Agent"] = USER_AGENT
      request["If-None-Match"] = etag if etag.present?

      raw_response = Net::HTTP.start(
        uri.host,
        uri.port,
        use_ssl: uri.scheme == "https",
        open_timeout: @open_timeout,
        read_timeout: @read_timeout
      ) do |http|
        http.request(request)
      end

      Response.new(
        status: raw_response.code.to_i,
        body: parse_body(raw_response.code.to_i, raw_response.body, raw_response.each_header.to_h),
        headers: raw_response.each_header.to_h
      )
    end

    def parse_body(status, body, headers)
      return nil if status == 304 || body.blank?
      return body unless json_payload?(body, headers)

      JSON.parse(body)
    rescue JSON::ParserError => error
      raise "Unable to parse GitHub response JSON: #{error.message}"
    end

    def json_payload?(body, headers)
      content_type = headers["content-type"].to_s
      content_type.include?("json") || body.lstrip.start_with?("{", "[")
    end
  end
end
