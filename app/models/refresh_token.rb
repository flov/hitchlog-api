class RefreshToken < ApplicationRecord
  belongs_to :user
  belongs_to :replaced_by, class_name: "RefreshToken", optional: true

  def self.digest(raw)
    Digest::SHA256.hexdigest(raw.to_s)
  end
end
