require "rails_helper"

RSpec.describe Geolocation::GeoData do
  let(:nil_fields) do
    described_class.members.to_h { |m| [ m, nil ] }
  end

  let(:full_fields) do
    {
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
    }
  end

  describe "construction and readers" do
    it "yields nil readers when every field is nil" do
      geo = described_class.new(**nil_fields)

      expect(geo.ip).to be_nil
      expect(geo.country_code).to be_nil
      expect(geo.country_name).to be_nil
      expect(geo.region_code).to be_nil
      expect(geo.region_name).to be_nil
      expect(geo.city).to be_nil
      expect(geo.zip).to be_nil
      expect(geo.latitude).to be_nil
      expect(geo.longitude).to be_nil
      expect(geo.time_zone).to be_nil
      expect(geo.continent_code).to be_nil
    end

    it "accepts all eleven keyword args" do
      geo = described_class.new(**full_fields)

      expect(geo.ip).to eq("8.8.8.8")
      expect(geo.country_code).to eq("US")
      expect(geo.country_name).to eq("United States")
      expect(geo.region_code).to eq("CA")
      expect(geo.region_name).to eq("California")
      expect(geo.city).to eq("Mountain View")
      expect(geo.zip).to eq("94043")
      expect(geo.latitude).to eq(37.4056)
      expect(geo.longitude).to eq(-122.0775)
      expect(geo.time_zone).to eq("America/Los_Angeles")
      expect(geo.continent_code).to eq("NA")
    end

    it "does not expose any setters" do
      geo = described_class.new(**full_fields)

      expect { geo.ip = "x" }.to raise_error(NoMethodError)
      expect { geo.country_code = "x" }.to raise_error(NoMethodError)
      expect { geo.time_zone = "x" }.to raise_error(NoMethodError)
    end
  end

  describe "#to_h" do
    it "returns a hash with all eleven field keys" do
      geo = described_class.new(**full_fields)

      expect(geo.to_h).to eq(full_fields)
    end

    it "includes keys even when values are nil" do
      geo = described_class.new(**nil_fields.merge(ip: "1.1.1.1"))

      expect(geo.to_h.keys.sort).to eq(described_class.members.sort)
      expect(geo.to_h[:country_code]).to be_nil
    end
  end

  describe "equality" do
    it "treats identical fields as ==" do
      expect(described_class.new(**full_fields)).to eq(described_class.new(**full_fields))
    end

    it "has matching #hash for equal instances" do
      a = described_class.new(**full_fields)
      b = described_class.new(**full_fields)

      expect(a.hash).to eq(b.hash)
    end

    it "is not equal when any field differs" do
      a = described_class.new(**full_fields)
      b = described_class.new(**full_fields.merge(city: "Different"))

      expect(a).not_to eq(b)
    end

    it "is never equal to non-GeoData objects" do
      geo = described_class.new(**full_fields)

      expect(geo).not_to eq(full_fields)
      expect(geo).not_to eq("8.8.8.8")
      expect(geo).not_to eq(nil)
    end

    it "supports #eql? as an alias for ==" do
      a = described_class.new(**full_fields)
      b = described_class.new(**full_fields)

      expect(a.eql?(b)).to be(true)
    end
  end
end
