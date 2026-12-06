# Tag inherits ActiveRecord::Base, not ApplicationRecord, so it lacks our
# deny-all Ransack defaults and Ransack raises for it. Allow only `name`, which
# the trips search uses as `rides_tags_name_eq` / `rides_tags_name_in`.
Rails.application.config.to_prepare do
  ActsAsTaggableOn::Tag.class_eval do
    def self.ransackable_attributes(_auth_object = nil) = %w[name]

    def self.ransackable_associations(_auth_object = nil) = []
  end
end
