require "rails_helper"

RSpec.describe "Rate limiting", type: :request do
  def from_ip(ip)
    {"REMOTE_ADDR" => ip}
  end

  def expect_rate_limited
    expect(response).to have_http_status(:too_many_requests)
    expect(JSON.parse(response.body)["error"]).to match(/too many requests/i)
  end

  describe "POST /users/sign_in" do
    it "allows 10 attempts per minute from one IP, then returns 429" do
      10.times do |i|
        post "/users/sign_in", params: {user: {email: "user#{i}@example.com", password: "x"}}, headers: from_ip("1.1.1.1")
        expect(response).to have_http_status(:unauthorized)
      end

      post "/users/sign_in", params: {user: {email: "other@example.com", password: "x"}}, headers: from_ip("1.1.1.1")
      expect_rate_limited
    end

    it "allows 5 attempts per 10 minutes for one email, even from different IPs" do
      5.times do |i|
        post "/users/sign_in", params: {user: {email: "victim@example.com", password: "x"}}, headers: from_ip("2.2.2.#{i}")
        expect(response).to have_http_status(:unauthorized)
      end

      post "/users/sign_in", params: {user: {email: "Victim@Example.com", password: "x"}}, headers: from_ip("2.2.2.99")
      expect_rate_limited
    end

    it "counts IPs separately" do
      10.times do |i|
        post "/users/sign_in", params: {user: {email: "user#{i}@example.com", password: "x"}}, headers: from_ip("3.3.3.3")
      end

      post "/users/sign_in", params: {user: {email: "fresh@example.com", password: "x"}}, headers: from_ip("4.4.4.4")
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "POST /users/password" do
    it "allows 5 requests per minute from one IP" do
      5.times do
        post "/users/password", params: {user: {email: "someone@example.com"}}
        expect(response).not_to have_http_status(:too_many_requests)
      end

      post "/users/password", params: {user: {email: "someone@example.com"}}
      expect_rate_limited
    end
  end

  describe "POST /users" do
    it "allows 5 sign-ups per minute from one IP" do
      5.times do |i|
        post "/users", params: {user: {email: "new#{i}@example.com", username: "new_#{i}", password: "password1", password_confirmation: "password1"}}
        expect(response).not_to have_http_status(:too_many_requests)
      end

      post "/users", params: {user: {email: "new9@example.com", username: "new_9", password: "password1", password_confirmation: "password1"}}
      expect_rate_limited
    end
  end

  describe "POST /mails/contact_form" do
    it "allows 3 messages per minute from one IP" do
      3.times do
        post "/mails/contact_form", params: {contact_form: {name: "A", email: "a@example.com", message: "hi"}}
        expect(response).not_to have_http_status(:too_many_requests)
      end

      post "/mails/contact_form", params: {contact_form: {name: "A", email: "a@example.com", message: "hi"}}
      expect_rate_limited
    end
  end
end
