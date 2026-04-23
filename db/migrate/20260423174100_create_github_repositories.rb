class CreateGithubRepositories < ActiveRecord::Migration[7.1]
  def change
    create_table :github_repositories do |t|
      t.bigint :github_id, null: false
      t.string :full_name
      t.string :api_url
      t.string :html_url
      t.text :description
      t.boolean :private_repository
      t.jsonb :raw_payload, null: false, default: {}
      t.string :etag
      t.datetime :last_fetched_at

      t.timestamps
    end

    add_index :github_repositories, :github_id, unique: true
  end
end
