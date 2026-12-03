class PhotoUploader < CarrierWave::Uploader::Base
  # Include RMagick or MiniMagick support:
  include CarrierWave::RMagick
  # include CarrierWave::MiniMagick

  if Rails.env.test? || ENV["S3_KEY"].blank? || ENV["S3_SECRET"].blank?
    storage :file
  else
    storage :fog
  end

  process resize_to_fit: [800, 800]

  version :small do
    process resize_to_fit: [415, 800]
  end

  version :thumb do
    process resize_to_limit: [80, 80]
  end

  def store_dir
    "uploads/#{model.class.to_s.underscore}/#{model.id}"
  end

  def cache_dir
    "#{Rails.root}/tmp/uploads"
  end

  def extension_allowlist
    %w[jpg jpeg gif png]
  end

  def filename
    "hitchhiking-from-#{model.trip.sanitize_address("from")}-to-#{model.trip.sanitize_address("to")}-#{model.id}#{File.extname(super)}" if original_filename
  end
end
