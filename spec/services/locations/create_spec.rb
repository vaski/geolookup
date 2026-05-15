require "rails_helper"

RSpec.describe Locations::Create do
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

  def with_provider(provider)
    prior = Geolocation.provider
    Geolocation.provider = provider
    yield
  ensure
    Geolocation.provider = prior
  end

  describe "blank-query short-circuit" do
    let(:raise_if_called) { FakeProvider.new(raise_error: StandardError.new("should not be called")) }

    it "returns 422 for nil query and never calls the provider" do
      with_provider(raise_if_called) do
        result = described_class.call(query: nil)
        expect(result.status).to eq(422)
        expect(result.body[:errors][0][:detail]).to eq("Query is required")
        expect(raise_if_called.call_count).to eq(0)
      end
    end

    it "returns 422 for empty-string query" do
      with_provider(raise_if_called) do
        result = described_class.call(query: "")
        expect(result.status).to eq(422)
        expect(result.body[:errors][0][:detail]).to eq("Query is required")
      end
    end

    it "returns 422 for whitespace-only query" do
      with_provider(raise_if_called) do
        result = described_class.call(query: "   ")
        expect(result.status).to eq(422)
        expect(result.body[:errors][0][:detail]).to eq("Query is required")
      end
    end

    it "returns 422 for non-string query (integer)" do
      with_provider(raise_if_called) do
        result = described_class.call(query: 12_345)
        expect(result.status).to eq(422)
        expect(result.body[:errors][0][:detail]).to eq("Query is required")
      end
    end

    it "places a JSON pointer on the source for validation errors" do
      with_provider(raise_if_called) do
        result = described_class.call(query: nil)
        expect(result.body[:errors][0][:source]).to eq(pointer: "/data/attributes/query")
      end
    end
  end

  describe "step 1 (parser) errors" do
    let(:raise_if_called) { FakeProvider.new(raise_error: StandardError.new("should not be called")) }

    it "short-circuits with 422 when the parser rejects the query" do
      with_provider(raise_if_called) do
        result = described_class.call(query: "hello world")
        expect(result.status).to eq(422)
        expect(result.body[:errors][0][:detail]).to be_a(String).and(be_present)
        expect(raise_if_called.call_count).to eq(0)
      end
    end
  end

  describe "step 2 (resolver) errors" do
    let(:fake_provider) { FakeProvider.new(geo_data: google_geo) }

    it "short-circuits with 422 when the resolver sets an error" do
      allow(Geolocation::HostResolver).to receive(:call) do |input|
        input.error = "Could not resolve host"
        input
      end

      with_provider(fake_provider) do
        result = described_class.call(query: "https://nope.invalid")
        expect(result.status).to eq(422)
        expect(result.body[:errors][0][:detail]).to eq("Could not resolve host")
        expect(fake_provider.call_count).to eq(0)
      end
    end
  end

  describe "step 3 (cache hit)" do
    let(:raise_if_called) { FakeProvider.new(raise_error: StandardError.new("should not be called")) }

    it "returns 200 for a cached IP query without hitting the provider" do
      Location.create!(ip: "8.8.8.8", country_code: "US")

      with_provider(raise_if_called) do
        result = described_class.call(query: "8.8.8.8")
        expect(result.status).to eq(:ok)
        expect(result.body[:data][:id]).to eq("8.8.8.8")
        expect(raise_if_called.call_count).to eq(0)
      end
    end

    it "returns 200 for a cached URL query (resolver populates ip)" do
      Location.create!(ip: "93.184.216.34", country_code: "US")
      allow(Geolocation::HostResolver).to receive(:call) do |input|
        input.ip = "93.184.216.34"
        input
      end

      with_provider(raise_if_called) do
        result = described_class.call(query: "https://example.com")
        expect(result.status).to eq(:ok)
        expect(result.body[:data][:id]).to eq("93.184.216.34")
      end
    end
  end

  describe "steps 4+5 (cache miss happy path)" do
    let(:fake_provider) { FakeProvider.new(geo_data: google_geo) }

    it "returns 201 with the new record on cache miss" do
      with_provider(fake_provider) do
        expect { described_class.call(query: "8.8.8.8") }.to change(Location, :count).by(1)
        expect(fake_provider.call_count).to eq(1)
      end
    end

    it "renders the full attribute set for the new record" do
      with_provider(fake_provider) do
        result = described_class.call(query: "8.8.8.8")
        expect(result.status).to eq(:created)
        expect(result.body[:data][:attributes][:country_code]).to eq("US")
        expect(result.body[:data][:attributes][:city]).to eq("Mountain View")
      end
    end
  end

  describe "step 4 errors" do
    let(:masked) { Geolocation::Lookup::GENERIC_ERROR_MESSAGE }

    before { allow(Rails.logger).to receive(:warn) }

    it "returns 422 with a masked detail when the provider raises RateLimitError" do
      provider = FakeProvider.new(raise_error: Geolocation::Providers::Base::RateLimitError.new("monthly limit reached"))
      with_provider(provider) do
        result = described_class.call(query: "8.8.8.8")
        expect(result.status).to eq(422)
        expect(result.body[:errors][0][:title]).to eq("Unprocessable Entity")
        expect(result.body[:errors][0][:detail]).to eq(masked)
      end
    end

    it "returns 422 with a masked detail when the provider raises TransportError" do
      provider = FakeProvider.new(raise_error: Geolocation::Providers::Base::TransportError.new("request timed out"))
      with_provider(provider) do
        result = described_class.call(query: "8.8.8.8")
        expect(result.status).to eq(422)
        expect(result.body[:errors][0][:title]).to eq("Unprocessable Entity")
        expect(result.body[:errors][0][:detail]).to eq(masked)
      end
    end

    it "returns 422 with a masked detail when the provider raises ResponseError" do
      provider = FakeProvider.new(raise_error: Geolocation::Providers::Base::ResponseError.new("invalid access key"))
      with_provider(provider) do
        result = described_class.call(query: "8.8.8.8")
        expect(result.status).to eq(422)
        expect(result.body[:errors][0][:detail]).to eq(masked)
      end
    end
  end

  describe "step 5 race condition" do
    let(:fake_provider) { FakeProvider.new(geo_data: google_geo) }

    it "rescues RecordNotUnique and re-finds the existing record" do
      pre_existing = Location.create!(ip: "8.8.8.8", country_code: "ZZ")

      # Cache check must miss the first time so we reach create_or_find.
      # find_by! after the rescue should then return the pre-existing row.
      allow(Location).to receive(:find_by).and_return(nil, pre_existing)
      allow(Location).to receive(:find_by!).and_return(pre_existing)
      allow(Location).to receive(:create!).and_raise(ActiveRecord::RecordNotUnique, "duplicate")

      with_provider(fake_provider) do
        result = described_class.call(query: "8.8.8.8")
        expect(result.status).to eq(:created)
        expect(result.body[:data][:attributes][:country_code]).to eq("ZZ")
      end
    end
  end

  describe "programming bugs propagate" do
    it "does not rescue ArgumentError" do
      provider = FakeProvider.new(raise_error: ArgumentError.new("oops"))
      with_provider(provider) do
        expect { described_class.call(query: "8.8.8.8") }.to raise_error(ArgumentError, "oops")
      end
    end
  end
end
