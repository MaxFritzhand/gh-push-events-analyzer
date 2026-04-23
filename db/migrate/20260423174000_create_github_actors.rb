class CreateGithubActors < ActiveRecord::Migration[7.1]
  def change
    create_table :github_actors do |t|
      t.bigint :github_id, null: false
      t.string :login
      t.string :display_login
      t.string :api_url
      t.string :avatar_url
      t.jsonb :raw_payload, null: false, default: {}
      t.string :etag
      t.datetime :last_fetched_at

      t.timestamps
    end

    add_index :github_actors, :github_id, unique: true
  end
end
