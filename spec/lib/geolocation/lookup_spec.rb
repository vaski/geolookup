require "rails_helper"

RSpec.describe Geolocation::Lookup do
  class FakeProvider
    def initialize(geo_data: nil, raise_error: nil)
      @geo_data = geo_data
      @raise_error = raise_error
      @call_count = 0
    end

    attr_reader :call_count

    def fetch(_input)
      @call_count += 1
      raise @raise_error if @raise_error
      @geo_data
    end
  end

  let(:google_geo) do
    Geolocation::GeoData.new(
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

  let(:valid_input) do
    Geolocation::Input.new(kind: :ipv4, value: "8.8.8.8", host: "8.8.8.8", ip: "8.8.8.8")
  end

  def with_provider(provider)
    prior = Geolocation.provider
    Geolocation.provider = provider
    yield
  ensure
    Geolocation.provider = prior
  end

  describe ".call" do
    it "stores the fetched GeoData on input and keeps input valid" do
      provider = FakeProvider.new(geo_data: google_geo)
      with_provider(provider) do
        described_class.call(valid_input)
      end

      expect(valid_input.geo_data).to eq(google_geo)
      expect(valid_input).to be_valid
    end

    it "masks RateLimitError with a generic message and logs the real reason" do
      provider = FakeProvider.new(
        raise_error: Geolocation::Providers::Base::RateLimitError.new("monthly limit reached")
      )
      expect(Rails.logger).to receive(:warn).with(/RateLimitError.*monthly limit reached/)

      with_provider(provider) do
        described_class.call(valid_input)
      end

      expect(valid_input).not_to be_valid
      expect(valid_input.error).to eq(described_class::GENERIC_ERROR_MESSAGE)
      expect(valid_input.geo_data).to be_nil
    end

    it "masks TransportError with a generic message and logs the real reason" do
      provider = FakeProvider.new(
        raise_error: Geolocation::Providers::Base::TransportError.new("read timed out")
      )
      expect(Rails.logger).to receive(:warn).with(/TransportError.*read timed out/)

      with_provider(provider) do
        described_class.call(valid_input)
      end

      expect(valid_input).not_to be_valid
      expect(valid_input.error).to eq(described_class::GENERIC_ERROR_MESSAGE)
    end

    it "masks ResponseError with a generic message and logs the real reason" do
      provider = FakeProvider.new(
        raise_error: Geolocation::Providers::Base::ResponseError.new("invalid access key")
      )
      expect(Rails.logger).to receive(:warn).with(/ResponseError.*invalid access key/)

      with_provider(provider) do
        described_class.call(valid_input)
      end

      expect(valid_input).not_to be_valid
      expect(valid_input.error).to eq(described_class::GENERIC_ERROR_MESSAGE)
    end

    it "returns the same input object (mutates in place)" do
      provider = FakeProvider.new(geo_data: google_geo)
      result = nil
      with_provider(provider) { result = described_class.call(valid_input) }

      expect(result).to be(valid_input)
    end

    it "is a no-op when input is already invalid" do
      provider = FakeProvider.new(geo_data: google_geo)
      invalid = Geolocation::Input.new(error: "earlier failure")

      with_provider(provider) { described_class.call(invalid) }

      expect(provider.call_count).to eq(0)
      expect(invalid.geo_data).to be_nil
    end

    it "is a no-op when input has no ip (defensive guard)" do
      provider = FakeProvider.new(geo_data: google_geo)
      ipless = Geolocation::Input.new(kind: :url, value: "https://example.com", host: "example.com")

      with_provider(provider) { described_class.call(ipless) }

      expect(provider.call_count).to eq(0)
      expect(ipless.geo_data).to be_nil
    end

    it "does not rescue programming bugs (ArgumentError propagates)" do
      provider = FakeProvider.new(raise_error: ArgumentError.new("oops"))
      with_provider(provider) do
        expect { described_class.call(valid_input) }.to raise_error(ArgumentError, "oops")
      end
    end
  end
end
