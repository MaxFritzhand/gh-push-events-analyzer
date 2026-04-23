class IngestionRun < ApplicationRecord
  validates :source, :status, :started_at, presence: true
end
