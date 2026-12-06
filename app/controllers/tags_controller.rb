class TagsController < ApplicationController
  DEFAULT_LIMIT = 30
  MAX_LIMIT = 100

  # GET /tags?q=jap&limit=20
  # Ride tags ordered by usage; `q` is a case-insensitive prefix.
  def index
    expires_in 10.minutes, public: true
    limit = params[:limit].to_i
    limit = DEFAULT_LIMIT unless limit.positive?
    tags = ActsAsTaggableOn::Tag
      .joins(:taggings)
      .where(taggings: {taggable_type: "Ride", context: "tags"})
      .group("tags.id")
      .select("tags.name, COUNT(taggings.id) AS count")
      .order(Arel.sql("COUNT(taggings.id) DESC"), "tags.name")
      .limit([limit, MAX_LIMIT].min)
    if params[:q].present?
      prefix = ActiveRecord::Base.sanitize_sql_like(params[:q].to_s.strip)
      tags = tags.where("tags.name ILIKE ?", "#{prefix}%")
    end
    @tags = tags
  end
end
