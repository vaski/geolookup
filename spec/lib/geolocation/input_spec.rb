require "rails_helper"

RSpec.describe Geolocation::Input do
  describe "construction and readers" do
    it "defaults every field to nil" do
      input = described_class.new

      expect(input.kind).to be_nil
      expect(input.value).to be_nil
      expect(input.host).to be_nil
      expect(input.ip).to be_nil
      expect(input.error).to be_nil
      expect(input.geo_data).to be_nil
    end

    it "accepts all five keyword args" do
      input = described_class.new(
        kind: :ipv4,
        value: "8.8.8.8",
        host: "8.8.8.8",
        ip: "8.8.8.8",
        error: nil
      )

      expect(input.kind).to eq(:ipv4)
      expect(input.value).to eq("8.8.8.8")
      expect(input.host).to eq("8.8.8.8")
      expect(input.ip).to eq("8.8.8.8")
    end

    it "does not expose setters for kind, value, host" do
      input = described_class.new(kind: :ipv4, value: "8.8.8.8", host: "8.8.8.8")

      expect { input.kind = :url }.to raise_error(NoMethodError)
      expect { input.value = "x" }.to raise_error(NoMethodError)
      expect { input.host = "x" }.to raise_error(NoMethodError)
    end

    it "exposes setters for ip and error" do
      input = described_class.new

      input.ip = "1.2.3.4"
      input.error = "boom"

      expect(input.ip).to eq("1.2.3.4")
      expect(input.error).to eq("boom")
    end

    it "exposes a setter for geo_data" do
      input = described_class.new
      geo = Geolocation::GeoData.new(
        ip: "1.2.3.4", country_code: nil, country_name: nil, region_code: nil,
        region_name: nil, city: nil, zip: nil, latitude: nil, longitude: nil,
        time_zone: nil, continent_code: nil
      )

      input.geo_data = geo

      expect(input.geo_data).to eq(geo)
    end
  end

  describe "#valid?" do
    it "is true when error is nil" do
      expect(described_class.new.valid?).to be(true)
    end

    it "is false when error is set" do
      expect(described_class.new(error: "x").valid?).to be(false)
    end

    it "toggles when error is written after construction" do
      input = described_class.new
      expect(input.valid?).to be(true)

      input.error = "boom"
      expect(input.valid?).to be(false)
    end
  end

  describe "kind predicates" do
    it "#ipv4? is only true for :ipv4" do
      expect(described_class.new(kind: :ipv4).ipv4?).to be(true)
      expect(described_class.new(kind: :ipv6).ipv4?).to be(false)
      expect(described_class.new(kind: :url).ipv4?).to be(false)
      expect(described_class.new.ipv4?).to be(false)
    end

    it "#ipv6? is only true for :ipv6" do
      expect(described_class.new(kind: :ipv6).ipv6?).to be(true)
      expect(described_class.new(kind: :ipv4).ipv6?).to be(false)
      expect(described_class.new(kind: :url).ipv6?).to be(false)
    end

    it "#ip_kind? is true for both ipv4 and ipv6, false for url" do
      expect(described_class.new(kind: :ipv4).ip_kind?).to be(true)
      expect(described_class.new(kind: :ipv6).ip_kind?).to be(true)
      expect(described_class.new(kind: :url).ip_kind?).to be(false)
      expect(described_class.new.ip_kind?).to be(false)
    end

    it "#url? is only true for :url" do
      expect(described_class.new(kind: :url).url?).to be(true)
      expect(described_class.new(kind: :ipv4).url?).to be(false)
    end
  end

  describe "#has_ip?" do
    it "is false when ip is nil" do
      expect(described_class.new.has_ip?).to be(false)
    end

    it "is false when ip is an empty string" do
      expect(described_class.new(ip: "").has_ip?).to be(false)
    end

    it "is true when ip is a non-empty string" do
      expect(described_class.new(ip: "1.2.3.4").has_ip?).to be(true)
    end

    it "becomes true after ip is set via writer" do
      input = described_class.new
      expect(input.has_ip?).to be(false)

      input.ip = "1.2.3.4"
      expect(input.has_ip?).to be(true)
    end
  end

  describe "#to_h" do
    it "returns every field" do
      input = described_class.new(kind: :ipv4, value: "v", host: "h", ip: "i", error: "e")

      expect(input.to_h).to eq(
        kind: :ipv4, value: "v", host: "h", ip: "i", error: "e",
        geo_data: nil
      )
    end

    it "reflects mutations to ip and error" do
      input = described_class.new(kind: :url, host: "example.com", value: "https://example.com")

      expect(input.to_h[:ip]).to be_nil
      expect(input.to_h[:error]).to be_nil

      input.ip = "93.184.216.34"
      input.error = "fail"

      expect(input.to_h[:ip]).to eq("93.184.216.34")
      expect(input.to_h[:error]).to eq("fail")
    end
  end

  describe "equality" do
    let(:fields) { { kind: :ipv4, value: "8.8.8.8", host: "8.8.8.8", ip: "8.8.8.8", error: nil } }

    it "treats identical fields as ==" do
      expect(described_class.new(**fields)).to eq(described_class.new(**fields))
    end

    it "has matching #hash for equal inputs" do
      a = described_class.new(**fields)
      b = described_class.new(**fields)

      expect(a.hash).to eq(b.hash)
    end

    it "is not equal when any field differs" do
      a = described_class.new(**fields)
      b = described_class.new(**fields.merge(ip: "1.1.1.1"))

      expect(a).not_to eq(b)
    end

    it "is never equal to non-Input objects" do
      input = described_class.new(**fields)

      expect(input).not_to eq(fields)
      expect(input).not_to eq("8.8.8.8")
      expect(input).not_to eq(nil)
    end
  end

  describe "mutation surface" do
    it "updates #ip and #has_ip? when ip is set" do
      input = described_class.new(kind: :url, host: "example.com")
      expect(input.has_ip?).to be(false)

      input.ip = "5.6.7.8"

      expect(input.ip).to eq("5.6.7.8")
      expect(input.has_ip?).to be(true)
    end

    it "flips #valid? to false when error is set" do
      input = described_class.new(kind: :url, host: "example.com")
      expect(input.valid?).to be(true)

      input.error = "boom"

      expect(input.valid?).to be(false)
    end
  end
end
