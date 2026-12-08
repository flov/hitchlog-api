require "rails_helper"

RSpec.describe "/rides", type: :request do
  let(:valid_attributes) {
    {
      ride: {
        id: 7321,
        vehicle: "bus",
        waiting_time: "13",
        story: "Took the Bemo out of town",
        title: "Hello ",
        experience: "very good"
      }
    }
  }
  let(:user) { create(:confirmed_user) }
  let(:trip) { create(:trip, user: user) }
  let(:ride) { create(:ride, trip: trip) }
  let(:valid_headers) {
    {
      "Accept" => "application/json",
      "Content-Type" => "application/json"
    }
  }
  let(:auth_headers) { JWTHelpers.auth_headers(valid_headers, user) }

  let(:invalid_attributes) {
    {experience: "non-existant"}
  }

  describe "GET /index" do
    def feed(params = {}, request_headers = valid_headers)
      get rides_url, params: params, headers: request_headers
      expect(response).to be_successful
      JSON.parse(response.body)
    end

    def ids(params = {}) = feed(params)["rides"].map { |r| r["id"] }

    it "renders a successful response" do
      ride
      get rides_url, headers: valid_headers, as: :json
      expect(response).to be_successful
      expect(response.body).to include('"already_liked":false')
    end

    it "paginates with metadata" do
      create_list(:ride, 13, trip: trip)
      body = feed
      expect(body["rides"].size).to eq(12)
      expect(body.slice("total_count", "total_pages", "current_page", "per_page"))
        .to eq("total_count" => 14, "total_pages" => 2, "current_page" => 1, "per_page" => 12)
    end

    it "caps per and pages" do
      first = create(:ride, trip: trip)
      second = create(:ride, trip: trip)
      expect(feed(per: 1, page: 2)["rides"].map { |r| r["id"] }).to eq([first.id])
      expect(feed(per: 1000)["per_page"]).to eq(50)
      expect(second).to be_persisted
    end

    it "filters by story, photo and video" do
      with_story = create(:ride, trip: trip, story: "a story")
      empty_story = create(:ride, trip: trip, story: "")
      photo = create(:ride, trip: trip)
      photo.update_column(:photo, "pic.jpg")
      video = create(:ride, trip: trip, youtube: "abcdefghijk")
      no_video = create(:ride, trip: trip, youtube: "")

      expect(ids(story: true)).to include(with_story.id)
      expect(ids(story: true)).not_to include(empty_story.id)
      photo_rides = feed(photo: true)["rides"]
      expect(photo_rides.map { |r| r["id"] }).to eq([photo.id])
      expect(photo_rides.first["photo"]["small"]).to have_key("url")
      expect(ids(video: true)).to eq([video.id])
      expect(ids(video: true)).not_to include(no_video.id)
    end

    it "filters by tag ignoring case" do
      tagged = create(:ride, trip: trip, tag_list: "japan")
      create(:ride, trip: trip, tag_list: "france")
      expect(ids(tag: "JAPAN")).to eq([tagged.id])
    end

    it "filters by country through country distances" do
      polish = create(:trip)
      polish.country_distances.create!(country: "Poland", country_code: "PL", distance: 10)
      polish_ride = create(:ride, trip: polish)
      create(:ride, trip: trip)
      expect(ids(country: "pl")).to match_array(polish.rides.pluck(:id))
      expect(ids(country: "pl")).to include(polish_ride.id)
    end

    it "filters by hitchhiker username ignoring case" do
      mine = create(:ride, trip: trip)
      create(:ride)
      expect(ids(user: user.username.upcase)).to match_array(trip.rides.pluck(:id))
      expect(ids(user: user.username.upcase)).to include(mine.id)
    end

    it "filters by experience, vehicle and gender" do
      match = create(:ride, trip: trip, experience: "very good", vehicle: "truck", gender: "female")
      create(:ride, trip: trip, experience: "bad", vehicle: "car", gender: "male")
      expect(ids(experience: "very good")).to eq([match.id])
      expect(ids(vehicle: "truck")).to eq([match.id])
      expect(ids(gender: "female")).to eq([match.id])
      expect(ids(vehicle: "spaceship")).to eq([])
    end

    it "sorts by likes" do
      create(:ride, trip: trip)
      liked = create(:ride, trip: trip)
      create(:like, ride: liked)
      expect(ids(sort: "likes").first).to eq(liked.id)
    end

    it "sorts randomly but stably for one seed" do
      create_list(:ride, 5, trip: trip)
      expect(ids(sort: "random", seed: 7)).to eq(ids(sort: "random", seed: 7))
    end

    it "mixes stably for one seed and differently for others" do
      create_list(:ride, 8, trip: trip, story: "a story")
      expect(ids(story: true, sort: "mix", seed: "a")).to eq(ids(story: true, sort: "mix", seed: "a"))
      orders = %w[a b c d e].map { |seed| ids(story: true, sort: "mix", seed: seed) }
      expect(orders.uniq.size).to be > 1
    end

    it "mixes long stories and photos to the front more often" do
      long = create(:ride, trip: trip, story: "x" * 300)
      create(:ride, trip: trip, story: "short")
      firsts = (1..100).map { |seed| ids(story: true, sort: "mix", seed: seed).first }
      # Weight 3 against 1: the long story comes first about 75 times. md5 makes this deterministic.
      expect(firsts.count(long.id)).to be > 60
    end

    it "filters by the day of departure in any year" do
      on_day = [create(:trip, departure: "2014-12-06 10:00", arrival: "2014-12-06 18:00"),
        create(:trip, departure: "2019-12-06 23:00", arrival: "2019-12-07 10:00")]
      create(:trip, departure: "2014-12-07 10:00", arrival: "2014-12-07 18:00")
      expect(ids(day: "12-06")).to match_array(on_day.flat_map { |t| t.rides.pluck(:id) })
      expect(ids(day: "12-6")).to match_array(Ride.pluck(:id))
    end

    it "includes a trip summary without the user's email" do
      ride
      body = feed
      summary = body["rides"].first["trip"]
      expect(summary["to_param"]).to eq(trip.to_param)
      expect(summary["user"]["username"]).to eq(user.username)
      expect(summary).to have_key("country_codes")
      expect(response.body).not_to include(user.email)
    end

    it "marks rides the current user already liked" do
      create(:like, ride: ride, user: user)
      body = feed({}, auth_headers)
      liked = body["rides"].find { |r| r["id"] == ride.id }
      expect(liked["already_liked"]).to be(true)
    end
  end

  describe "PATCH /update" do
    context "with valid parameters" do
      let(:new_attributes) {
        {
          experience: "bad",
          tag_list: "first tag, second tag"
        }
      }

      it "updates the requested ride" do
        patch ride_url(ride),
          params: new_attributes, headers: auth_headers, as: :json
        ride.reload
        expect(ride.experience).to eq("bad")
        expect(ride.tag_list).to eq(["first tag", "second tag"])
      end

      it "renders a JSON response with the ride" do
        patch ride_url(ride),
          params: new_attributes, headers: auth_headers, as: :json
        expect(response).to have_http_status(:ok)
        expect(response.content_type).to match(a_string_including("application/json"))
      end
    end

    context "with invalid parameters" do
      it "renders a JSON response with errors for the ride" do
        patch ride_url(ride),
          params: invalid_attributes, headers: auth_headers, as: :json
        expect(response).to have_http_status(:unprocessable_entity)
        expect(response.content_type).to match(a_string_including("application/json"))
      end
    end
  end

  describe "DELETE /destroy" do
    context "logged in" do
      context "as the owner" do
        it "destroys the requested ride" do
          ride
          expect {
            delete ride_url(ride), headers: auth_headers, as: :json
          }.to change(Ride, :count).by(-1)
        end
      end

      context "as a different user" do
        it "does not destroy the requested ride" do
          ride
          expect {
            delete ride_url(ride), headers: JWTHelpers.auth_headers(valid_headers, create(:confirmed_user)), as: :json
          }.to change(Ride, :count).by(0)
          expect(response).to have_http_status(:forbidden)
        end
      end
    end

    context "logged out" do
      it "does not destroy the requested ride" do
        ride
        expect {
          delete ride_url(ride), headers: valid_headers, as: :json
        }.to change(Ride, :count).by(0)
        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe "PUT /like" do
    context "not logged in" do
      it "returns unauthorized" do
        put like_ride_url(ride.id), as: :json, headers: valid_headers
        expect(response).to have_http_status(:unauthorized)
      end
    end
    context "logged in" do
      context "user has not liked the ride" do
        it "creates a new like" do
          expect {
            put like_ride_url(ride.id), headers: auth_headers, as: :json
          }.to change(Like, :count).by(1)
          expect(response).to have_http_status(:created)
          expect(response.content_type).to match(a_string_including("application/json"))
          expect(response.body).to include('"already_liked":true')
        end

        it "updates the ride's likes count" do
          expect {
            put like_ride_url(ride.id), headers: auth_headers, as: :json
          }.to change(ride.likes, :count).by(1)
        end

        it "updates the trip's likes count" do
          put like_ride_url(ride.id), headers: auth_headers, as: :json
          expect(Trip.find(trip.id).likes_count).to eq(1)
        end

        it "sends a notification email to the trip owner" do
          expect {
            put like_ride_url(ride.id), headers: auth_headers, as: :json
          }.to change { ActionMailer::Base.deliveries.count }.by(1)
          expect(ActionMailer::Base.deliveries.last.subject).to eq("[Hitchlog] Someone liked your ride!")
        end
      end

      context "user has already liked the ride" do
        it "does not create a new like" do
          ride.likes.create(user: user)
          expect {
            put like_ride_url(ride.id), headers: auth_headers, as: :json
          }.to change(Like, :count).by(0)
          expect(response).to have_http_status(:unprocessable_entity)
          expect(response.body).to include("You already liked this Ride")
        end
      end
    end
  end

  describe "#liked_by?" do
    it "returns true if the trip is liked by the user" do
      like = FactoryBot.create(:like, ride: ride)
      expect(ride.liked_by?(like.user)).to eq(true)
    end
  end
end
