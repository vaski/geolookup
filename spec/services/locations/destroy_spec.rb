require "rails_helper"

RSpec.describe Locations::Destroy do
  describe ".call" do
    it "returns 204 with a nil body and deletes the record" do
      Location.create!(ip: "8.8.8.8")
      result = described_class.call(ip: "8.8.8.8")

      expect(result.status).to eq(:no_content)
      expect(result.body).to be_nil
      expect(Location.find_by(ip: "8.8.8.8")).to be_nil
    end

    it "returns 404 when the record does not exist" do
      result = described_class.call(ip: "203.0.113.42")

      expect(result.status).to eq(404)
      expect(result.body[:errors][0][:title]).to eq("Not Found")
      expect(result.body[:errors][0][:detail]).to include("203.0.113.42")
    end

    it "returns 404 on the second call after a successful delete" do
      Location.create!(ip: "1.1.1.1")
      first = described_class.call(ip: "1.1.1.1")
      second = described_class.call(ip: "1.1.1.1")

      expect(first.status).to eq(:no_content)
      expect(second.status).to eq(404)
    end
  end
end
