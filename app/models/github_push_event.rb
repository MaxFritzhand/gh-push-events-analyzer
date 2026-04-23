class GithubPushEvent < ApplicationRecord
  belongs_to :github_actor, optional: true
  belongs_to :github_repository, optional: true

  validates :github_event_id, presence: true, uniqueness: true
  validates :event_type, :repository_identifier, :push_identifier, :ref, :head, :before, presence: true
end
