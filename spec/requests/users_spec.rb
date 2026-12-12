require "rails_helper"

RSpec.describe UsersController, type: :request do
  let(:invalid_attributes) { {blabla: "yoo"} }
  let(:user) { create(:confirmed_user) }
  let(:another_user) { create(:confirmed_user) }
  let(:unconfirmed_user) { create(:user) }
  let(:headers) {
    {
      "Accept" => "application/json",
      "Content-Type" => "application/json"
    }
  }
  let(:auth_headers) { JWTHelpers.auth_headers(headers, user) }

  describe "GET /geomap" do
    it "returns a success response" do
      get geomap_user_url(user), headers: headers
      expect(response).to be_successful
    end
  end

  describe "GET /me" do
    context "logged in" do
      it "renders a JSON response with the user" do
        get me_users_url, headers: auth_headers, as: :json
        expect(response).to be_successful
      end
    end

    context "logged out" do
      it "returns unauthenticated" do
        get me_users_url, headers: headers, as: :json
        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe "POST /send_message" do
    context "signed in" do
      it "logged in user should not be able to send message to himself" do
        post send_message_user_url(user.username),
          headers: auth_headers,
          params: {message: "hello"},
          as: :json
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "sends a message to another user" do
        # stub send_message method of UserMailer
        # allow(UserMailer).to receive(:send_message).and_return(double(deliver_now: true))
        post send_message_user_url(another_user.username),
          params: {message: "hello"}.to_json,
          headers: auth_headers, as: :json
        expect(response).to be_successful
        expect(UserMailer.deliveries.count).to eq(1)
      end
    end

    context "signed out" do
      it "returns unauthenticated" do
        post send_message_user_url(user.username), headers: headers, as: :json
        expect(response).to have_http_status(:unauthorized)
      end
    end
  end

  describe "GET /profile" do
    it "renders a JSON response with the user" do
      get profile_user_url(user), headers: headers, as: :json
      expect(response).to be_successful
    end

    it "includes driver genders and the average trip duration" do
      trip = create(:trip, user: user, departure: "2020-01-01 10:00", arrival: "2020-01-01 16:00")
      create(:ride, trip: trip, gender: "female")
      create(:ride, trip: trip, gender: "mixed")
      create(:trip, user: user, departure: "2020-01-02 10:00", arrival: "2020-01-01 10:00")
      get profile_user_url(user), headers: headers, as: :json
      body = JSON.parse(response.body)
      expect(body["driver_genders"]).to eq({"male" => 0, "female" => 1, "mixed" => 1})
      expect(body["average_trip_duration_hours"]).to eq(6.0)
    end
  end

  describe "GET /index" do
    it "renders a successful response" do
      user
      get users_url, as: :json
      expect(response).to be_successful
    end

    it "does not list users without trips" do
      user
      get users_url, as: :json
      expect(response).to be_successful
      expect(JSON.parse(response.body)["users"].size).to eq(0)
    end

    it "paginates users for users with trips" do
      25.times do
        u = create(:confirmed_user)
        u.trips << create(:trip)
      end
      get users_url({page: 2}), as: :json
      expect(JSON.parse(response.body)["users"].size).to eq(1)
    end
  end

  describe "POST /confirm" do
    it "renders an error when token is not present" do
      post confirm_users_url(user), as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "renders an error when token is invalid" do
      post confirm_users_url(user, "invalid")
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "renders a successful response when token is valid" do
      unconfirmed_user
      post confirm_users_url,
        params: {confirmation_token: unconfirmed_user.confirmation_token},
        as: :json
      expect(response).to be_successful
    end
  end

  describe "GET /show" do
    context "query by id" do
      it "renders a successful response" do
        get user_url(user.id), as: :json
        expect(response).to be_successful
      end
    end
    context "query by username" do
      it "renders a successful response" do
        get user_url(user.username), as: :json
        user_url(user.username, {username: true})
        expect(response).to be_successful
      end
    end
  end

  describe "PATCH /update" do
    context "with valid parameters" do
      let(:new_attributes) {
        {username: "new_username", about_you: "new_about_you"}
      }

      it "updates the requested user" do
        user
        patch "/users/#{user.username}",
          params: {user: new_attributes},
          headers: auth_headers,
          as: :json
        user.reload
        expect(user.username).to eq("new_username")
        expect(user.about_you).to eq("new_about_you")
      end

      it "renders a JSON response with the user" do
        patch user_url(user),
          params: {user: new_attributes}, headers: auth_headers, as: :json
        expect(response).to have_http_status(:ok)
        expect(response.content_type).to match(a_string_including("application/json"))
      end
    end
  end

  describe "PATCH /update with a profile picture" do
    let(:image) { Rack::Test::UploadedFile.new(Rails.root.join("spec/support/images/thumb.png"), "image/png") }
    let(:upload_headers) { JWTHelpers.auth_headers({"Accept" => "application/json"}, user) }

    it "stores an uploaded picture and returns its URL" do
      patch "/users/#{user.username}", params: {user: {avatar: image}}, headers: upload_headers
      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body["avatar_url"]).to start_with("/uploads/user/avatar/#{user.id}/")
      expect(body["has_uploaded_avatar"]).to eq(true)
    end

    it "removes the picture and falls back to Gravatar" do
      user.update!(avatar: image)
      patch "/users/#{user.username}", params: {user: {remove_avatar: "1"}}, headers: upload_headers
      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body["avatar_url"]).to start_with("https://www.gravatar.com/avatar/#{user.md5_email}")
      expect(body["has_uploaded_avatar"]).to eq(false)
      expect(user.reload.avatar).to be_blank
    end

    it "does not change another user's picture" do
      patch "/users/#{another_user.username}", params: {user: {avatar: image}}, headers: upload_headers
      expect(response).to have_http_status(:unauthorized)
      expect(another_user.reload.avatar).to be_blank
    end
  end

  describe "DELETE /destroy" do
    it "destroys the requested user" do
      user
      expect {
        delete user_url(user), headers: auth_headers, as: :json
      }.to change(User, :count).by(-1)
      expect(response).to have_http_status(:no_content)
    end

    it "deletes everything the user made and everything attached to it" do
      ride = create(:ride, trip: create(:trip, user: user))
      create(:like, user: another_user, ride: ride)
      other_ride = create(:ride, trip: create(:trip, user: another_user))
      create(:like, user: user, ride: other_ride)
      create(:comment, user: user, trip: other_ride.trip)
      create(:comment, user: another_user, trip: ride.trip)
      create(:post_comment, user: user, post: create(:post, user: another_user))
      create(:notification, mailer_method: "send_message", issued_by: user)
      create(:authentication, user: user)
      create(:future_trip, user: user)
      user.refresh_tokens.create!(token_digest: "digest", expires_at: 1.day.from_now)

      delete user_url(user), headers: auth_headers, as: :json

      expect(response).to have_http_status(:no_content)
      expect(User.exists?(user.id)).to be(false)
      expect(Trip.where(user_id: user.id)).to be_empty
      expect(Ride.exists?(ride.id)).to be(false)
      expect(Like.count).to eq(0)
      expect(other_ride.reload.likes_count).to eq(0)
      expect(Comment.count).to eq(0)
      expect(PostComment.count).to eq(0)
      expect(Notification.count).to eq(0)
      expect(RefreshToken.count).to eq(0)
      expect(Ride.exists?(other_ride.id)).to be(true)
    end

    it "clears the refresh cookie" do
      post "/users/sign_in", params: {user: {email: user.email, password: user.password}}
      expect(cookies[:refresh_token]).to be_present

      delete user_url(user), headers: auth_headers, as: :json
      expect(response).to have_http_status(:no_content)
      expect(cookies[:refresh_token]).to be_blank
    end

    it "does not delete another user" do
      user
      another_user
      expect {
        delete user_url(another_user), headers: auth_headers, as: :json
      }.not_to change(User, :count)
      expect(response).to have_http_status(:unauthorized)
    end

    it "requires a login" do
      user
      expect {
        delete user_url(user), headers: headers, as: :json
      }.not_to change(User, :count)
      expect(response).to have_http_status(:unauthorized)
    end

    it "refuses to delete a blog author" do
      create(:post, user: user)
      expect {
        delete user_url(user), headers: auth_headers, as: :json
      }.not_to change(User, :count)
      expect(response).to have_http_status(:unprocessable_entity)
    end
  end
end
