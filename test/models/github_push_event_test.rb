require "test_helper"

class GithubPushEventTest < ActiveSupport::TestCase
  test "requires structured push fields" do
    event = GithubPushEvent.new

    assert_not event.valid?
    assert_includes event.errors[:github_event_id], "can't be blank"
    assert_includes event.errors[:push_identifier], "can't be blank"
    assert_includes event.errors[:ref], "can't be blank"
  end
end
