require "rails_helper"

RSpec.describe "Refresh tokens", type: :request do
  def sign_in_user(user)
    post "/users/sign_in", params: {user: {email: user.email, password: user.password}}
    expect(response).to have_http_status(:ok)
  end

  def authorization
    response.headers["Authorization"]
  end

  describe "POST /users/sign_in" do
    it "sets a refresh cookie and an access token" do
      user = create(:confirmed_user)
      sign_in_user(user)

      expect(cookies[:refresh_token]).to be_present
      expect(authorization).to start_with("Bearer ")
      expect(user.refresh_tokens.where(revoked_at: nil).count).to eq(1)
    end
  end

  describe "POST /users/token/refresh" do
    let(:user) { create(:confirmed_user) }

    it "rotates the refresh cookie and returns a new access token" do
      sign_in_user(user)
      previous = cookies[:refresh_token]
      previous_jwt = authorization

      post "/users/token/refresh"
      expect(response).to have_http_status(:ok)
      expect(cookies[:refresh_token]).to be_present
      expect(cookies[:refresh_token]).not_to eq(previous)
      expect(authorization).to start_with("Bearer ")
      expect(authorization).not_to eq(previous_jwt)

      get "/users/me", headers: {"Authorization" => authorization, "Accept" => "application/json"}
      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)["username"]).to eq(user.username)
    end

    it "rejects an expired refresh token" do
      sign_in_user(user)
      user.refresh_tokens.last.update!(expires_at: 1.minute.ago)

      post "/users/token/refresh"
      expect(response).to have_http_status(:unauthorized)
      expect(cookies[:refresh_token]).to be_blank
    end

    it "revokes every session when a revoked refresh token is reused" do
      sign_in_user(user)
      stolen = cookies[:refresh_token]

      post "/users/token/refresh"
      expect(response).to have_http_status(:ok)
      rotated = cookies[:refresh_token]

      cookies[:refresh_token] = stolen
      post "/users/token/refresh"
      expect(response).to have_http_status(:unauthorized)

      cookies[:refresh_token] = rotated
      post "/users/token/refresh"
      expect(response).to have_http_status(:unauthorized)
      expect(user.refresh_tokens.where(revoked_at: nil)).to be_empty
    end

    it "rejects a missing refresh cookie" do
      post "/users/token/refresh"
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "DELETE /users/sign_out" do
    it "revokes the refresh token even without an access token" do
      user = create(:confirmed_user)
      sign_in_user(user)

      delete "/users/sign_out"
      expect(response).to have_http_status(:ok)
      expect(user.refresh_tokens.where(revoked_at: nil)).to be_empty

      post "/users/token/refresh"
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
