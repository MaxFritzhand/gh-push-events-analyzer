require "test_helper"

module Github
  class ClientTest < ActiveSupport::TestCase
    EVENTS_URL = "https://api.github.com/events".freeze

    test "sends conditional request headers and handles not modified" do
      stub_request(:get, EVENTS_URL)
        .with(
          headers: {
            "Accept" => "application/vnd.github+json",
            "If-None-Match" => "W/\"known\"",
            "User-Agent" => "strongmind-coding-exercise",
            "X-Github-Api-Version" => "2022-11-28"
          }
        )
        .to_return(
          status: 304,
          headers: {
            "ETag" => "W/\"known\"",
            "X-Poll-Interval" => "60",
            "X-RateLimit-Limit" => "60",
            "X-RateLimit-Remaining" => "59",
            "X-RateLimit-Reset" => "1776968300"
          }
        )

      response = Client.new.get_json(EVENTS_URL, etag: "W/\"known\"")

      assert response.not_modified?
      assert_equal "W/\"known\"", response.etag
      assert_equal 60, response.poll_interval
      assert_equal 59, response.rate_limit_remaining
    end

    test "retries retryable responses and eventually succeeds" do
      sleeps = []
      stub_request(:get, EVENTS_URL)
        .to_return({ status: 503, body: "unavailable" }, { status: 200, body: "[]", headers: { "ETag" => "next" } })

      response = Client.new(sleeper: ->(seconds) { sleeps << seconds }).get_json(EVENTS_URL)

      assert response.success?
      assert_equal [1], sleeps
    end

    test "recognizes rate limited responses" do
      stub_request(:get, EVENTS_URL)
        .to_return(
          status: 403,
          body: '{"message":"API rate limit exceeded"}',
          headers: {
            "Content-Type" => "application/json",
            "X-RateLimit-Remaining" => "0",
            "X-RateLimit-Reset" => "1776968300"
          }
        )

      response = Client.new.get_json(EVENTS_URL)

      assert response.rate_limited?
      assert_equal 0, response.rate_limit_remaining
    end
  end
end
