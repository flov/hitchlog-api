class RidesController < ApplicationController
  before_action :set_ride, only: %i[show update destroy]
  before_action :authenticate_user!, only: %i[like create update destroy]
  before_action :prove_ownership, only: %i[update destroy]

  FEED_PER_PAGE = 12
  FEED_MAX_PER_PAGE = 50

  # GET /rides?story=true&photo=&video=&tag=&experience=&vehicle=&gender=
  #            &country=PL&user=&sort=newest|likes|longest|random&seed=&page=&per=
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
