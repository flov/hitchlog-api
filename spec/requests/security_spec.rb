require "rails_helper"

RSpec.describe "Security", type: :request do
  let(:headers) { {"Accept" => "application/json", "Content-Type" => "application/json"} }

  describe "GET /trips search allowlist" do
    let!(:victim) { create(:confirmed_user) }
    let!(:trip) { create(:trip, user: victim) }

    def trip_count_for(query)
      get trips_url, params: {q: query.to_json}, headers: headers
      expect(response).to be_successful
      JSON.parse(response.body)["trips"].size
    end

    it "does not allow searching on the user's password hash" do
      real_prefix = victim.encrypted_password[0, 10]
      expect(trip_count_for(user_encrypted_password_start: real_prefix))
        .to eq(trip_count_for(user_encrypted_password_start: "nope"))
    end

    it "does not allow searching on the user's email or confirmation token" do
      expect(trip_count_for(user_email_eq: victim.email))
        .to eq(trip_count_for(user_email_eq: "nobody@example.com"))
      victim.update_column(:confirmation_token, "secret-token")
      expect(trip_count_for(user_confirmation_token_eq: "secret-token"))
        .to eq(trip_count_for(user_confirmation_token_eq: "other"))
    end

    it "still supports the filters used by the frontend" do
      other = create(:trip, from_country_code: "FR")
      create(:ride, trip: trip, experience: "very good")
      expect(trip_count_for(from_country_code_eq: "FR")).to eq(1)
      expect(trip_count_for(user_id_eq: victim.id)).to eq(1)
      expect(trip_count_for(rides_experience_eq: "very good")).to eq(1)
      expect(trip_count_for(rides_story_present: true)).to eq(1)
      expect(trip_count_for(from_lat_gt: 50, from_lat_lt: 54, from_lng_gt: 10, from_lng_lt: 15))
        .to eq(Trip.where(from_lat: 50..54, from_lng: 10..15).count)
      expect(other).to be_persisted
    end

    it "supports the ride tag filter and nothing else on tags" do
      create(:ride, trip: trip, tag_list: "japan")
      expect(trip_count_for(rides_tags_name_eq: "japan")).to eq(1)
      expect(trip_count_for(rides_tags_taggings_count_gt: 99999)).to eq(trip_count_for({}))
      expect(trip_count_for(rides_trip_user_email_eq: victim.email))
        .to eq(trip_count_for(rides_trip_user_email_eq: "nobody@example.com"))
    end
  end

  describe "DELETE /posts/:id" do
    let!(:admin) { create(:confirmed_user, id: 1) }
    let(:not_admin) { create(:confirmed_user, id: 2) }
    let!(:post_entity) { create(:post, user: admin) }

    it "does not let a non-admin delete a post" do
      expect {
        delete post_url(post_entity), headers: JWTHelpers.auth_headers(headers, not_admin), as: :json
      }.not_to change(Post, :count)
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "user email exposure" do
    let!(:user) { create(:confirmed_user) }

    it "does not include email in GET /users/:id" do
      get user_url(user), as: :json
      expect(JSON.parse(response.body)).not_to have_key("email")
    end

    it "does not include emails in GET /users" do
      create(:trip, user: user)
      get users_url, as: :json
      expect(response.body).not_to include(user.email)
    end

    it "still includes email in GET /users/me" do
      get me_users_url, headers: JWTHelpers.auth_headers(headers, user), as: :json
      expect(JSON.parse(response.body)["email"]).to eq(user.email)
    end
  end

  describe "POST /users/password" do
    let!(:user) { create(:confirmed_user) }

    it "responds identically for known and unknown emails and leaks no user data" do
      post user_password_url, params: {user: {email: user.email}}, as: :json
      known = [response.status, response.body]
      post user_password_url, params: {user: {email: "nobody@example.com"}}, as: :json
      unknown = [response.status, response.body]

      expect(known).to eq(unknown)
      expect(known.first).to eq(200)
      expect(known.last).not_to include(user.email)
    end
  end

  describe "PATCH /rides/:id" do
    let(:owner) { create(:confirmed_user) }
    let(:ride) { create(:ride, trip: create(:trip, user: owner)) }
    let(:someone_elses_trip) { create(:trip) }

    it "does not let the owner move the ride to another user's trip" do
      patch ride_url(ride),
        params: {trip_id: someone_elses_trip.id, title: "new"},
        headers: JWTHelpers.auth_headers(headers, owner), as: :json
      expect(ride.reload.trip_id).not_to eq(someone_elses_trip.id)
    end
  end
end
