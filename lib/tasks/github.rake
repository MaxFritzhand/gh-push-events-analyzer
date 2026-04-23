namespace :github do
  desc "Ingest GitHub public PushEvents into PostgreSQL"
  task ingest: :environment do
    success = Ingestion::RunGithubEvents.call
    abort("GitHub ingestion failed") unless success
  end
end
