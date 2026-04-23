# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.1].define(version: 2026_04_23_174300) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "plpgsql"

  create_table "github_actors", force: :cascade do |t|
    t.bigint "github_id", null: false
    t.string "login"
    t.string "display_login"
    t.string "api_url"
    t.string "avatar_url"
    t.jsonb "raw_payload", default: {}, null: false
    t.string "etag"
    t.datetime "last_fetched_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["github_id"], name: "index_github_actors_on_github_id", unique: true
  end

  create_table "github_push_events", force: :cascade do |t|
    t.string "github_event_id", null: false
    t.string "event_type", null: false
    t.bigint "repository_identifier", null: false
    t.bigint "push_identifier", null: false
    t.string "ref", null: false
    t.string "head", null: false
    t.string "before", null: false
    t.boolean "public_event"
    t.datetime "occurred_at"
    t.jsonb "raw_payload", default: {}, null: false
    t.bigint "github_actor_id"
    t.bigint "github_repository_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["github_actor_id"], name: "index_github_push_events_on_github_actor_id"
    t.index ["github_event_id"], name: "index_github_push_events_on_github_event_id", unique: true
    t.index ["github_repository_id"], name: "index_github_push_events_on_github_repository_id"
    t.index ["occurred_at"], name: "index_github_push_events_on_occurred_at"
    t.index ["push_identifier"], name: "index_github_push_events_on_push_identifier"
    t.index ["repository_identifier"], name: "index_github_push_events_on_repository_identifier"
  end

  create_table "github_repositories", force: :cascade do |t|
    t.bigint "github_id", null: false
    t.string "full_name"
    t.string "api_url"
    t.string "html_url"
    t.text "description"
    t.boolean "private_repository"
    t.jsonb "raw_payload", default: {}, null: false
    t.string "etag"
    t.datetime "last_fetched_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["github_id"], name: "index_github_repositories_on_github_id", unique: true
  end

  create_table "ingestion_runs", force: :cascade do |t|
    t.string "source", null: false
    t.string "status", null: false
    t.datetime "started_at", null: false
    t.datetime "finished_at"
    t.integer "response_status"
    t.string "etag"
    t.integer "poll_interval"
    t.integer "rate_limit_limit"
    t.integer "rate_limit_remaining"
    t.datetime "rate_limit_reset_at"
    t.integer "processed_events_count", default: 0, null: false
    t.integer "persisted_events_count", default: 0, null: false
    t.integer "skipped_events_count", default: 0, null: false
    t.integer "failed_events_count", default: 0, null: false
    t.text "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  add_foreign_key "github_push_events", "github_actors"
  add_foreign_key "github_push_events", "github_repositories"
end
