require "rails_helper"

RSpec.describe Locations::Show do
  describe ".call" do
    it "returns 200 with the serialized record when ip exists" do
      Location.create!(ip: "8.8.8.8", country_code: "US")
      result = described_class.call(ip: "8.8.8.8")

      expect(result.status).to eq(:ok)
      expect(result.body[:data][:id]).to eq("8.8.8.8")
      expect(result.body[:data][:attributes][:country_code]).to eq("US")
    end

    it "returns 404 with an error envelope when ip is not found" do
      result = described_class.call(ip: "203.0.113.42")

      expect(result.status).to eq(404)
      expect(result.body[:errors][0][:status]).to eq("404")
      expect(result.body[:errors][0][:title]).to eq("Not Found")
      expect(result.body[:errors][0][:detail]).to include("203.0.113.42")
    end

    it "treats equivalent IPv6 forms as the same record" do
      Location.create!(ip: "::1")
      result = described_class.call(ip: "0:0:0:0:0:0:0:1")
      expect(result.status).to eq(:ok)
    end
  end
end
