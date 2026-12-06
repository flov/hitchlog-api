require "rails_helper"

RSpec.describe "/tags", type: :request do
  before do
    create(:ride, tag_list: "Japan, winter")
    create(:ride, tag_list: "japanese food, Japan")
    create(:ride, tag_list: "Ninja")
    ActsAsTaggableOn::Tag.create!(name: "unused")
  end

  def tags(params = {})
    get tags_url, params: params, headers: {"Accept" => "application/json"}
    expect(response).to be_successful
    JSON.parse(response.body)
  end

  it "returns ride tags ordered by usage" do
    body = tags
    expect(body.first).to eq({"name" => "Japan", "count" => 2})
    expect(body.map { |t| t["name"] }).to match_array(["Japan", "winter", "japanese food", "Ninja"])
  end

  it "excludes unused tags" do
    expect(tags.map { |t| t["name"] }).not_to include("unused")
  end

  it "filters by a case-insensitive prefix" do
    expect(tags(q: "jap").map { |t| t["name"] }).to match_array(["Japan", "japanese food"])
  end

  it "escapes wildcards in the prefix" do
    expect(tags(q: "%")).to eq([])
  end

  it "limits the number of tags" do
    expect(tags(limit: 1).size).to eq(1)
    expect(tags(limit: 0).size).to eq(4)
  end
end
