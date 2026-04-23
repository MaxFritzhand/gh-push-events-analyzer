require "test_helper"

module Ingestion
  class RunGithubEventsTest < ActiveSupport::TestCase
    EVENTS_URL = "https://api.github.com/events".freeze
    ACTOR_URL = "https://api.github.com/users/octocat".freeze
    REPOSITORY_URL = "https://api.github.com/repos/octo/example".freeze

    setup do
      GithubPushEvent.delete_all
      GithubActor.delete_all
      GithubRepository.delete_all
      IngestionRun.delete_all
    end

    test "persists push events and enrichments" do
      stub_successful_ingest

      assert_difference -> { GithubPushEvent.count }, 1 do
        assert_difference -> { GithubActor.count }, 1 do
          assert_difference -> { GithubRepository.count }, 1 do
            assert RunGithubEvents.call(logger: Logger.new(nil))
          end
        end
      end

      event = GithubPushEvent.first
      assert_equal "12345", event.github_event_id
      assert_equal 88, event.repository_identifier
      assert_equal 77, event.push_identifier
      assert_equal "refs/heads/main", event.ref
      assert_equal "deadbeef", event.head
      assert_equal "beadfeed", event.before
      assert_equal "octocat", event.github_actor.login
      assert_equal "octo/example", event.github_repository.full_name
      assert_equal "succeeded", IngestionRun.last.status
    end

    test "is idempotent across repeated runs" do
      stub_successful_ingest
      assert RunGithubEvents.call(logger: Logger.new(nil))

      stub_successful_ingest

      assert_no_difference -> { GithubPushEvent.count } do
        assert RunGithubEvents.call(logger: Logger.new(nil))
      end
    end

    test "skips non push events" do
      stub_request(:get, EVENTS_URL)
        .to_return(status: 200, body: [issue_comment_event].to_json, headers: response_headers)

      assert RunGithubEvents.call(logger: Logger.new(nil))
      run = IngestionRun.last

      assert_equal 0, GithubPushEvent.count
      assert_equal 1, run.skipped_events_count
      assert_equal "succeeded", run.status
    end

    test "handles malformed push events gracefully" do
      stub_request(:get, EVENTS_URL)
        .to_return(status: 200, body: [malformed_push_event].to_json, headers: response_headers)

      assert RunGithubEvents.call(logger: Logger.new(nil))
      run = IngestionRun.last

      assert_equal 0, GithubPushEvent.count
      assert_equal 1, run.failed_events_count
      assert_equal "partial_success", run.status
    end

    test "records no change runs from etag" do
      IngestionRun.create!(
        source: EVENTS_URL,
        status: "succeeded",
        started_at: Time.current,
        finished_at: Time.current,
        etag: "W/\"known\""
      )

      stub_request(:get, EVENTS_URL)
        .with(headers: { "If-None-Match" => "W/\"known\"" })
        .to_return(status: 304, headers: response_headers.merge("ETag" => "W/\"known\""))

      assert RunGithubEvents.call(logger: Logger.new(nil))

      run = IngestionRun.last
      assert_equal "no_changes", run.status
      assert_equal 304, run.response_status
    end

    private

    def stub_successful_ingest
      stub_request(:get, EVENTS_URL)
        .to_return(status: 200, body: [push_event].to_json, headers: response_headers.merge("ETag" => "W/\"feed\""))

      stub_request(:get, ACTOR_URL)
        .to_return(
          status: 200,
          body: {
            id: 99,
            login: "octocat",
            url: ACTOR_URL,
            avatar_url: "https://avatars.githubusercontent.com/u/99?"
          }.to_json,
          headers: response_headers.merge("ETag" => "W/\"actor\"")
        )

      stub_request(:get, REPOSITORY_URL)
        .to_return(
          status: 200,
          body: {
            id: 88,
            full_name: "octo/example",
            url: REPOSITORY_URL,
            html_url: "https://github.com/octo/example",
            description: "Example repository",
            private: false
          }.to_json,
          headers: response_headers.merge("ETag" => "W/\"repo\"")
        )
    end

    def response_headers
      {
        "Content-Type" => "application/json",
        "X-Poll-Interval" => "60",
        "X-RateLimit-Limit" => "60",
        "X-RateLimit-Remaining" => "59",
        "X-RateLimit-Reset" => "1776968300"
      }
    end

    def push_event
      {
        id: "12345",
        type: "PushEvent",
        actor: {
          id: 99,
          login: "octocat",
          display_login: "octocat",
          url: ACTOR_URL,
          avatar_url: "https://avatars.githubusercontent.com/u/99?"
        },
        repo: {
          id: 88,
          name: "octo/example",
          url: REPOSITORY_URL
        },
        payload: {
          repository_id: 88,
          push_id: 77,
          ref: "refs/heads/main",
          head: "deadbeef",
          before: "beadfeed"
        },
        public: true,
        created_at: "2026-04-23T17:12:43Z"
      }
    end

    def issue_comment_event
      {
        id: "99999",
        type: "IssueCommentEvent",
        payload: {}
      }
    end

    def malformed_push_event
      event = push_event
      event[:payload][:before] = nil
      event
    end
  end
end
