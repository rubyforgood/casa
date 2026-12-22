require_relative "production"

Rails.application.configure do
  # Skip master key enforcement during Docker build-time asset precompilation.
  config.require_master_key = ENV["SECRET_KEY_BASE_DUMMY"].blank?

  # Reuse production encrypted credentials when staging credentials do not exist.
  config.credentials.content_path = Rails.root.join("config/credentials/production.yml.enc")

  # Store uploaded files locally on staging by default (or use Azure Blob if configured).
  config.active_storage.service = ENV.fetch("ACTIVE_STORAGE_SERVICE", "local").to_sym

  # Skip http-to-https redirect for Kamal's /health check endpoint.
  config.ssl_options = {redirect: {exclude: ->(request) { request.path == "/health" }}}
  config.silence_healthcheck_path = "/health"
end
