class RidesController < ApplicationController
  before_action :set_ride, only: %i[show update destroy]
  before_action :authenticate_user!, only: %i[like create update destroy]
  before_action :prove_ownership, only: %i[update destroy]

  FEED_PER_PAGE = 12
  FEED_MAX_PER_PAGE = 50
  # Weighted random order (Efraimidis-Spirakis): u ** (1 / weight), highest first, where u is a
  # per-seed pseudo-random number in (0, 1). A ride with weight 3 is about 3x as likely to come
  # before a ride with weight 1. Weight: 1, plus 2 for a story of 300+ characters, plus 2 for a photo.
  MIX_ORDER = <<~SQL.squish
    power(
      (('x' || substr(md5(rides.id::text || ?), 1, 8))::bit(32)::bigint + 1) / 4294967297.0,
      1.0 / (1
        + CASE WHEN LENGTH(rides.story) >= 300 THEN 2 ELSE 0 END
        + CASE WHEN COALESCE(rides.photo, '') <> '' THEN 2 ELSE 0 END)
    ) DESC
  SQL

  # GET /rides?story=true&photo=&video=&tag=&experience=&vehicle=&gender=
  #            &country=PL&user=&day=MM-DD&sort=newest|likes|longest|random|mix&seed=&page=&per=
  def index
    per = params[:per].to_i
    @per = per.positive? ? [per, FEED_MAX_PER_PAGE].min : FEED_PER_PAGE
    @rides = feed_scope.reorder(*feed_order)
      .preload(:tags, trip: [:user, :country_distances])
      .page(params[:page]).per(@per)
    @liked_ride_ids = if current_user
      Like.where(user_id: current_user.id, ride_id: @rides.map(&:id)).pluck(:ride_id).to_set
    else
      Set.new
    end
  end

  # PATCH/PUT /rides/1.json
  def update
    if @ride.update(ride_params)
      render :show, status: :ok, location: @ride
    else
      render json: @ride.errors, status: :unprocessable_entity
    end
  end

  # DELETE /rides/1.json
  def destroy
    @ride.destroy
  end

  # PUT /rides/1/like.json
  def like
    @ride = Ride.find(params[:id])
    @like = @ride.likes.build(user: current_user)
    @ride.trip.update(likes_count: @ride.trip.likes_count + 1)
    if @like.save
      RideMailer.notify_about_liked_ride(@ride).deliver_now
      render :show, status: :created, location: @trip
    else
      render json: @like.errors.messages.values.flatten, status: :unprocessable_entity
    end
  end

  private

  def feed_scope
    scope = Ride.all
    scope = scope.with_story if boolean_param(:story)
    scope = scope.with_photo if boolean_param(:photo)
    scope = scope.with_video if boolean_param(:video)
    scope = scope.with_tag(params[:tag].to_s) if params[:tag].present?
    scope = scope.through_country(params[:country].to_s) if params[:country].present?
    scope = scope.by_hitchhiker(params[:user].to_s) if params[:user].present?
    if (month_day = params[:day].to_s.match(/\A(\d{2})-(\d{2})\z/))
      scope = scope.departed_on_day(month_day[1].to_i, month_day[2].to_i)
    end
    %i[experience vehicle gender].each do |attr|
      scope = scope.where(attr => params[attr].to_s) if params[attr].present?
    end
    scope
  end

  def feed_order
    case params[:sort]
    when "likes" then [Arel.sql("COALESCE(rides.likes_count, 0) DESC"), {id: :desc}]
    when "longest" then [Arel.sql("LENGTH(rides.story) DESC NULLS LAST"), {id: :desc}]
    when "random" # stable across pages for one seed
      [Arel.sql(Ride.sanitize_sql_array(["md5(rides.id::text || ?)", params[:seed].to_s]))]
    when "mix" # random, but long stories and photos come up more often; stable for one seed
      [Arel.sql(Ride.sanitize_sql_array([MIX_ORDER, params[:seed].to_s])), {id: :desc}]
    else [{id: :desc}]
    end
  end

  def boolean_param(key) = ActiveModel::Type::Boolean.new.cast(params[key])

  def prove_ownership
    if @ride.trip.user != current_user
      render json: {errors: "You are not authorized"}, status: :forbidden
    end
  end

  # Use callbacks to share common setup or constraints between actions.
  def set_ride
    @ride = Ride.find(params[:id])
  end

  # Only allow a list of trusted parameters through.
  def ride_params
    params.permit(
      :title,
      :photo_cache,
      :photo_caption,
      :photo,
      :story,
      :waiting_time,
      :tag_list,
      :duration,
      :experience,
      :vehicle,
      :youtube,
      :gender
    )
  end
end
