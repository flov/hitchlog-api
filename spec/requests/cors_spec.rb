require "rails_helper"

RSpec.describe "CORS", type: :request do
  def preflight(origin)
    options "/trips", headers: {
      "Origin" => origin,
      "Access-Control-Request-Method" => "POST",
      "Access-Control-Request-Headers" => "Authorization, Content-Type"
    }
  end

  it "allows the frontend origin, with credentials" do
    preflight("http://localhost:3000")

    expect(response.headers["Access-Control-Allow-Origin"]).to eq("http://localhost:3000")
    expect(response.headers["Access-Control-Allow-Credentials"]).to eq("true")
  end

  it "does not allow other origins" do
    preflight("https://evil.example.com")

    expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
  end

  it "exposes only the Authorization header" do
    get "/trips", headers: {"Origin" => "http://localhost:3000"}

    expect(response.headers["Access-Control-Expose-Headers"]).to eq("Authorization")
  end
end
