class CreateIngestionRuns < ActiveRecord::Migration[7.1]
  def change
    create_table :ingestion_runs do |t|
      t.string :source, null: false
      t.string :status, null: false
      t.datetime :started_at, null: false
      t.datetime :finished_at
      t.integer :response_status
      t.string :etag
      t.integer :poll_interval
      t.integer :rate_limit_limit
      t.integer :rate_limit_remaining
      t.datetime :rate_limit_reset_at
      t.integer :processed_events_count, null: false, default: 0
      t.integer :persisted_events_count, null: false, default: 0
      t.integer :skipped_events_count, null: false, default: 0
      t.integer :failed_events_count, null: false, default: 0
      t.text :last_error

      t.timestamps
    end
  end
end
