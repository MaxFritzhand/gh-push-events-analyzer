class CreateGithubPushEvents < ActiveRecord::Migration[7.1]
  def change
    create_table :github_push_events do |t|
      t.string :github_event_id, null: false
      t.string :event_type, null: false
      t.bigint :repository_identifier, null: false
      t.bigint :push_identifier, null: false
      t.string :ref, null: false
      t.string :head, null: false
      t.string :before, null: false
      t.boolean :public_event
      t.datetime :occurred_at
      t.jsonb :raw_payload, null: false, default: {}
      t.references :github_actor, foreign_key: true
      t.references :github_repository, foreign_key: true

      t.timestamps
    end

    add_index :github_push_events, :github_event_id, unique: true
    add_index :github_push_events, :repository_identifier
    add_index :github_push_events, :push_identifier
    add_index :github_push_events, :occurred_at
  end
end
