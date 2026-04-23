class GithubRepository < ApplicationRecord
  has_many :github_push_events, dependent: :nullify

  validates :github_id, presence: true, uniqueness: true
end
