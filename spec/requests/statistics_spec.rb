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
end
