require "rails_helper"

RSpec.describe "Google sign-in", type: :request do
  let(:credential) { "google-id-token" }

  around do |example|
    original = ENV["GOOGLE_CLIENT_ID"]
    ENV["GOOGLE_CLIENT_ID"] = "test-client-id"
    example.run
  ensure
    ENV["GOOGLE_CLIENT_ID"] = original
  end

  def stub_google(payload)
    allow(Google::Auth::IDTokens).to receive(:verify_oidc)
      .with(credential, aud: "test-client-id")
      .and_return(payload.stringify_keys)
  end

  def authorization
    response.headers["Authorization"]
  end

  it "signs in a known Google account and sets a refresh cookie" do
    user = create(:confirmed_user)
    create(:authentication, user: user, provider: "google", uid: "sub-1")
    stub_google("sub" => "sub-1", "email" => "other@example.com", "email_verified" => true, "name" => "Ada")

    post "/users/auth/google", params: {credential: credential}
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body).dig("user", "id")).to eq(user.id)
    expect(authorization).to start_with("Bearer ")
    expect(cookies[:refresh_token]).to be_present
  end

  it "links a verified Google email to an existing account" do
    user = create(:confirmed_user, email: "ada@example.com")
    stub_google("sub" => "sub-new", "email" => "Ada@Example.com", "email_verified" => true, "name" => "Ada")

    post "/users/auth/google", params: {credential: credential}
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body).dig("user", "id")).to eq(user.id)
    expect(user.authentications.find_by(provider: "google", uid: "sub-new")).to be_present
    expect(cookies[:refresh_token]).to be_present
  end

  it "does not link an unverified Google email" do
    user = create(:confirmed_user, email: "ada@example.com")
    stub_google("sub" => "sub-new", "email" => "ada@example.com", "email_verified" => false, "name" => "Ada")

    post "/users/auth/google", params: {credential: credential}
    expect(response).to have_http_status(:unauthorized)
    expect(user.authentications).to be_empty
    expect(cookies[:refresh_token]).to be_blank
  end

  it "asks a new Google user for a username and does not create the account yet" do
    stub_google("sub" => "sub-new", "email" => "ada@example.com", "email_verified" => true, "name" => "Ada Lovelace")

    expect {
      post "/users/auth/google", params: {credential: credential}
    }.not_to change(User, :count)

    body = JSON.parse(response.body)
    expect(response).to have_http_status(:ok)
    expect(body["needs_username"]).to eq(true)
    expect(body["signup_token"]).to be_present
    expect(body["suggested_username"]).to eq("AdaLovelace")
    expect(body["email"]).to eq("ada@example.com")
    expect(cookies[:refresh_token]).to be_blank
    expect(authorization).to be_blank
  end

  it "creates the user when onboarding finishes" do
    stub_google("sub" => "sub-new", "email" => "ada@example.com", "email_verified" => true, "name" => "Ada Lovelace")
    post "/users/auth/google", params: {credential: credential}
    signup_token = JSON.parse(response.body)["signup_token"]

    expect {
      post "/users/auth/google/complete", params: {
        signup_token: signup_token,
        user: {username: "ada", gender: "female", date_of_birth: "1990-01-02"}
      }
    }.to change(User, :count).by(1)

    expect(response).to have_http_status(:ok)
    expect(authorization).to start_with("Bearer ")
    expect(cookies[:refresh_token]).to be_present

    user = User.find_by(email: "ada@example.com")
    expect(user).to be_confirmed
    expect(user.username).to eq("ada")
    expect(user.gender).to eq("female")
    expect(user.authentications.find_by(provider: "google", uid: "sub-new")).to be_present
  end

  it "returns validation errors when the username is taken" do
    create(:confirmed_user, username: "ada")
    stub_google("sub" => "sub-new", "email" => "ada@example.com", "email_verified" => true, "name" => "Ada")
    post "/users/auth/google", params: {credential: credential}
    signup_token = JSON.parse(response.body)["signup_token"]

    expect {
      post "/users/auth/google/complete", params: {
        signup_token: signup_token,
        user: {username: "ada"}
      }
    }.not_to change(User, :count)

    expect(response).to have_http_status(:unprocessable_entity)
    expect(JSON.parse(response.body)["error"]).to match(/username/i)
  end

  it "rejects an expired signup token" do
    token = Rails.application.message_verifier(:google_signup).generate(
      {"sub" => "sub-new", "email" => "ada@example.com", "name" => "Ada"},
      expires_at: 1.minute.ago,
      purpose: :google_signup
    )

    post "/users/auth/google/complete", params: {signup_token: token, user: {username: "ada"}}
    expect(response).to have_http_status(:unauthorized)
    expect(User.find_by(email: "ada@example.com")).to be_nil
  end

  describe "Google profile picture" do
    let(:picture) { "https://lh3.googleusercontent.com/a/abc=s96-c" }
    let(:stored) { "https://lh3.googleusercontent.com/a/abc=s256-c" }

    it "stores the picture of a known Google account" do
      user = create(:confirmed_user)
      create(:authentication, user: user, provider: "google", uid: "sub-1")
      stub_google("sub" => "sub-1", "email" => user.email, "email_verified" => true, "picture" => picture)

      post "/users/auth/google", params: {credential: credential}
      expect(user.reload.google_avatar_url).to eq(stored)
      expect(JSON.parse(response.body).dig("user", "avatar_url")).to eq(stored)
    end

    it "stores the picture when linking an existing account" do
      user = create(:confirmed_user, email: "ada@example.com")
      stub_google("sub" => "sub-new", "email" => "ada@example.com", "email_verified" => true, "picture" => picture)

      post "/users/auth/google", params: {credential: credential}
      expect(user.reload.google_avatar_url).to eq(stored)
    end

    it "stores the picture of a new Google user" do
      stub_google("sub" => "sub-new", "email" => "ada@example.com", "email_verified" => true, "picture" => picture)
      post "/users/auth/google", params: {credential: credential}
      signup_token = JSON.parse(response.body)["signup_token"]

      post "/users/auth/google/complete", params: {signup_token: signup_token, user: {username: "ada"}}
      expect(User.find_by(email: "ada@example.com").google_avatar_url).to eq(stored)
    end

    it "keeps the uploaded picture in front of the Google one" do
      user = create(:confirmed_user)
      user.update!(avatar: Rack::Test::UploadedFile.new(Rails.root.join("spec/support/images/thumb.png"), "image/png"))
      create(:authentication, user: user, provider: "google", uid: "sub-1")
      stub_google("sub" => "sub-1", "email" => user.email, "email_verified" => true, "picture" => picture)

      post "/users/auth/google", params: {credential: credential}
      expect(JSON.parse(response.body).dig("user", "avatar_url")).to eq(user.reload.avatar.url)
    end
  end

  it "rejects an invalid Google credential" do
    allow(Google::Auth::IDTokens).to receive(:verify_oidc)
      .and_raise(Google::Auth::IDTokens::VerificationError, "bad token")

    post "/users/auth/google", params: {credential: credential}
    expect(response).to have_http_status(:unauthorized)
  end
end
