require "rails_helper"

RSpec.describe LocationSerializer do
  describe ".render" do
    let(:location) do
      Location.create!(
        ip: "8.8.8.8",
        country_code: "US",
        country_name: "United States",
        region_code: "CA",
        region_name: "California",
        city: "Mountain View",
        zip: "94043",
        latitude: 37.4056,
        longitude: -122.0775,
        time_zone: "America/Los_Angeles",
        continent_code: "NA"
      )
    end

    it "produces a JSON:API document with the expected envelope" do
      doc = described_class.render(location)

      expect(doc).to have_key(:data)
      expect(doc[:data][:type]).to eq("locations")
      expect(doc[:data][:id]).to eq("8.8.8.8")
      expect(doc[:data][:id]).to be_a(String)
    end

    it "serialises ip as a string in attributes (not an IPAddr)" do
      attributes = described_class.render(location)[:data][:attributes]
      expect(attributes[:ip]).to eq("8.8.8.8")
      expect(attributes[:ip]).to be_a(String)
    end

    it "includes all 13 attribute keys" do
      attributes = described_class.render(location)[:data][:attributes]
      expected_keys = %i[
        ip country_code country_name region_code region_name city zip
        latitude longitude time_zone continent_code created_at updated_at
      ]
      expect(attributes.keys).to match_array(expected_keys)
    end

    it "includes self links on the resource and at the top level" do
      doc = described_class.render(location)
      expected_link = "/api/v1/locations/8.8.8.8"
      expect(doc[:data][:links][:self]).to eq(expected_link)
      expect(doc[:links][:self]).to eq(expected_link)
    end

    it "uses Postgres' canonical IPv6 form for id and links" do
      ipv6 = Location.create!(ip: "2001:db8::1")
      doc = described_class.render(ipv6)
      expect(doc[:data][:id]).to eq(ipv6.ip.to_s)
      expect(doc[:data][:links][:self]).to eq("/api/v1/locations/#{ipv6.ip}")
      expect(doc[:links][:self]).to eq("/api/v1/locations/#{ipv6.ip}")
    end
  end

  describe ".render_errors" do
    it "wraps a single error in an array" do
      doc = described_class.render_errors(status: 404, title: "Not Found", detail: "missing")
      expect(doc[:errors]).to be_an(Array)
      expect(doc[:errors].length).to eq(1)
    end

    it "stringifies the status code" do
      doc = described_class.render_errors(status: 422, title: "Unprocessable Entity", detail: "bad")
      expect(doc[:errors][0][:status]).to eq("422")
      expect(doc[:errors][0][:status]).to be_a(String)
    end

    it "includes title and detail verbatim" do
      doc = described_class.render_errors(status: 502, title: "Bad Gateway", detail: "upstream broke")
      expect(doc[:errors][0][:title]).to eq("Bad Gateway")
      expect(doc[:errors][0][:detail]).to eq("upstream broke")
    end

    it "omits source when pointer is not given" do
      doc = described_class.render_errors(status: 404, title: "Not Found", detail: "missing")
      expect(doc[:errors][0]).not_to have_key(:source)
    end

    it "includes source.pointer when pointer is given" do
      doc = described_class.render_errors(
        status: 422,
        title: "Unprocessable Entity",
        detail: "bad query",
        pointer: "/data/attributes/query"
      )
      expect(doc[:errors][0][:source]).to eq(pointer: "/data/attributes/query")
    end
  end
end
