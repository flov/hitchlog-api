class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # Ransack search params come straight from the client (TripsController#index),
  # so nothing is searchable unless a model explicitly allowlists it.
  def self.ransackable_attributes(auth_object = nil)
    []
  end

  def self.ransackable_associations(auth_object = nil)
    []
  end
end
