# Only the Hitchlog frontend may call the API from a browser.
# CORS_ORIGINS is a comma-separated list, for example
# "https://hitchlog.com,https://www.hitchlog.com". Production must set it.
cors_origins = ENV["CORS_ORIGINS"].presence || begin
  raise KeyError, "CORS_ORIGINS must be set in production" if Rails.env.production?

  "http://localhost:3000,http://localhost:3002"
end

Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins(*cors_origins.split(",").map(&:strip))
    resource "*",
      headers: :any,
      methods: [:get, :post, :put, :patch, :delete, :options, :head],
      expose: ["Authorization"],
      credentials: true
  end
end
