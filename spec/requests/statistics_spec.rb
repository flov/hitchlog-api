require "rails_helper"

RSpec.describe "Statistics", type: :request do
  describe "GET /top_10" do
    it "returns http success" do
      11.times do |i|
        create(:user, gender: "male", username: "user#{i}", trips: [
          create(:trip, distance: 1000 * i)
        ])
      end
      get "/statistics/top_10", as: :json
      expect(response.body).to include("male")
    end

    it "works with fewer than 11 hitchhikers" do
      create(:trip, user: create(:user), distance: 5000)
      get "/statistics/top_10", as: :json
      expect(response).to have_http_status(:success)
      expect(JSON.parse(response.body).size).to eq(1)
    end
  end

  describe "GET /age_for_trips" do
    it "returns http success" do
      get "/statistics/age_for_trips", as: :json
      expect(response).to have_http_status(:success)
    end
  end

  describe "GET /waiting_time" do
    it "returns http success" do
      get "/statistics/waiting_time", as: :json
      expect(response).to have_http_status(:success)
    end
  end

  describe "GET /users_by_gender" do
    it "returns http success" do
      create(:user, gender: "male")
      create(:user, gender: "female")
      create(:user, gender: "non-binary")
      get "/statistics/users_by_gender", as: :json
      expect(response).to have_http_status(:success)
    end

    it "returns zeros when no user has a gender" do
      create(:user, gender: nil)
      get "/statistics/users_by_gender", as: :json
      expect(response).to have_http_status(:success)
      expect(JSON.parse(response.body).map { |g| g["value"] }).to eq([0, 0, 0])
    end
  end

  describe "GET /overview" do
    def overview
      get "/statistics/overview", as: :json
      expect(response).to have_http_status(:success)
      JSON.parse(response.body)
    end

    it "returns zeros and nulls for an empty database" do
      body = overview
      expect(body["totals"].values).to all(eq(0))
      expect(body["driver_genders"]).to eq({"male" => 0, "female" => 0, "mixed" => 0})
      expect(body["waiting_time"]["average_minutes"]).to be_nil
      expect(body["trip_duration"]["median_hours"]).to be_nil
    end

    it "aggregates rides and trips" do
      trip = create(:trip, number_of_rides: 0, distance: 100_000,
        departure: "2020-01-01 10:00", arrival: "2020-01-01 12:00")
      create(:ride, trip: trip, gender: "female", vehicle: "truck", waiting_time: 10,
        story: "a story", youtube: "abcdefghijk")
      create(:ride, trip: trip, gender: "male", vehicle: "car", waiting_time: 50, story: "")
      create(:trip, number_of_rides: 0, departure: "2020-01-02 10:00", arrival: "2020-01-01 10:00")
      create(:trip, number_of_rides: 0, departure: "2020-01-01 10:00", arrival: "2020-03-01 10:00")

      body = overview
      expect(body["totals"]).to include("trips" => 3, "rides" => 2, "stories" => 1, "videos" => 1)
      expect(body["driver_genders"]).to eq({"male" => 1, "female" => 1, "mixed" => 0})
      expect(body["vehicles"]).to include("truck" => 1, "car" => 1, "bus" => 0)
      expect(body["waiting_time"]).to include("rides" => 2, "average_minutes" => 30.0, "median_minutes" => 30.0)
      buckets = body["waiting_time"]["buckets"].to_h { |b| [[b["min"], b["max"]], b["rides"]] }
      expect(buckets[[6, 10]]).to eq(1)
      expect(buckets[[31, 60]]).to eq(1)
      expect(body["trip_duration"]).to eq({"trips" => 1, "average_hours" => 2.0, "median_hours" => 2.0})
      expect(body["speed"]["median_kmh"]).to eq(50.0)
    end
  end
end
