class AvatarUploader < CarrierWave::Uploader::Base
  include CarrierWave::RMagick

  if Rails.env.test? || ENV["S3_KEY"].blank? || ENV["S3_SECRET"].blank?
    storage :file
  else
    storage :fog
  end

  process resize_to_fill: [400, 400]

  # Local development without S3: keep avatars in public/ so this API serves them,
  # with absolute URLs (the frontend puts the S3 host in front of relative ones).
  if Rails.env.development? && (ENV["S3_KEY"].blank? || ENV["S3_SECRET"].blank?)
    def root = Rails.public_path

    def asset_host = ENV.fetch("API_URL", "http://localhost:3001")

    def enable_processing = true
  end

  def store_dir
    "uploads/user/avatar/#{model.id}"
  end

  def cache_dir
    "#{Rails.root}/tmp/uploads"
  end

  def extension_allowlist
    %w[jpg jpeg gif png]
  end

  def size_range
    1..5.megabytes
  end

  # A new name for every upload, so caches never show the old picture.
  def filename
    "#{secure_token}#{File.extname(super)}" if original_filename
  end

  private

  def secure_token
    model.instance_variable_get(:@avatar_token) ||
      model.instance_variable_set(:@avatar_token, SecureRandom.hex(10))
  end
end
