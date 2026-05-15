require "rails_helper"

RSpec.describe "Api::V1::Locations", type: :request do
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

  JSONAPI_MEDIA_TYPE = "application/vnd.api+json".freeze

  def google_geo(ip: "8.8.8.8")
    Geolocation::GeoData.new(
      ip: ip,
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

  def json
    JSON.parse(response.body, symbolize_names: true)
  end

  def post_locations(query:, extra_headers: {})
    post "/api/v1/locations",
         params: { data: { type: "locations", attributes: { query: query } } }.to_json,
         headers: { "Content-Type" => JSONAPI_MEDIA_TYPE }.merge(extra_headers)
  end

  def with_access_key(value)
    prior = ENV["ACCESS_KEY"]
    ENV["ACCESS_KEY"] = value
    yield
  ensure
    ENV["ACCESS_KEY"] = prior
  end

  def bearer_headers(token)
    { "Authorization" => "Bearer #{token}" }
  end

  shared_examples "a JSON:API success response" do
    it "carries the correct media type" do
      expect(response.media_type).to eq(JSONAPI_MEDIA_TYPE)
    end

    it "has a single resource object under data" do
      expect(json[:data]).to be_a(Hash)
      expect(json[:data][:type]).to eq("locations")
      expect(json[:data][:id]).to be_a(String)
      expect(json[:data][:attributes][:ip]).to eq(json[:data][:id])
    end

    it "has self links on the resource and at the document root" do
      expected = "/api/v1/locations/#{json[:data][:id]}"
      expect(json[:data][:links][:self]).to eq(expected)
      expect(json[:links][:self]).to eq(expected)
    end
  end

  shared_examples "a JSON:API error response" do |status:, title:, pointer: nil|
    it "carries the correct media type" do
      expect(response.media_type).to eq(JSONAPI_MEDIA_TYPE)
    end

    it "has an errors array with the expected error shape" do
      expect(json[:errors]).to be_an(Array)
      expect(json[:errors].length).to be >= 1
      error = json[:errors][0]
      expect(error[:status]).to eq(status.to_s)
      expect(error[:title]).to eq(title)
      expect(error[:detail]).to be_a(String)
      expect(error[:detail]).not_to be_empty
    end

    if pointer
      it "places source.pointer on the error" do
        expect(json[:errors][0][:source]).to eq(pointer: pointer)
      end
    end
  end

  # ----- POST -----
  describe "POST /api/v1/locations" do
    context "with canonical JSON:API body" do
      before do
        with_provider(FakeProvider.new(geo_data: google_geo)) do
          post "/api/v1/locations",
               params: { data: { type: "locations", attributes: { query: "8.8.8.8" } } }.to_json,
               headers: { "Content-Type" => "application/vnd.api+json" }
        end
      end

      it "returns 201" do
        expect(response).to have_http_status(:created)
      end

      it "creates a Location row" do
        expect(Location.find_by(ip: "8.8.8.8")).to be_present
      end

      include_examples "a JSON:API success response"
    end

    context "with simple body shape (no longer supported)" do
      before do
        with_provider(FakeProvider.new(geo_data: google_geo)) do
          post "/api/v1/locations",
               params: { query: "8.8.8.8" }.to_json,
               headers: { "Content-Type" => "application/json" }
        end
      end

      it "returns 422 (canonical JSON:API shape required)" do
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json[:errors][0][:detail]).to eq("Query is required")
      end

      it "does not create a Location row" do
        expect(Location.count).to eq(0)
      end
    end

    context "with a URL query (resolver populates ip)" do
      before do
        allow(Geolocation::HostResolver).to receive(:call) do |input|
          input.ip = "93.184.216.34"
          input
        end

        with_provider(FakeProvider.new(geo_data: google_geo(ip: "93.184.216.34"))) do
          post_locations(query: "https://example.com/path")
        end
      end

      it "returns 201" do
        expect(response).to have_http_status(:created)
      end

      it "uses the resolved IP as the resource id" do
        expect(json[:data][:id]).to eq("93.184.216.34")
      end

      it "stores the record so GET on the resolved IP works" do
        get "/api/v1/locations/93.184.216.34"
        expect(response).to have_http_status(:ok)
      end

      include_examples "a JSON:API success response"
    end

    context "when the IP is already cached" do
      before do
        Location.create!(ip: "8.8.8.8", country_code: "US")
      end

      it "returns 200 (not 201) and never calls the provider" do
        provider = FakeProvider.new(raise_error: StandardError.new("should not be called"))
        with_provider(provider) do
          post_locations(query: "8.8.8.8")
        end
        expect(response).to have_http_status(:ok)
        expect(provider.call_count).to eq(0)
      end
    end

    # --- POST validation matrix ---
    context "missing query (empty body)" do
      before do
        post "/api/v1/locations",
             params: "{}",
             headers: { "Content-Type" => "application/json" }
      end

      it "returns 422" do
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "does not create a Location row" do
        expect(Location.count).to eq(0)
      end

      it "uses 'query is required' as the detail" do
        expect(json[:errors][0][:detail]).to eq("Query is required")
      end

      include_examples "a JSON:API error response",
                       status: 422,
                       title: "Unprocessable Entity",
                       pointer: "/data/attributes/query"
    end

    context "empty string query" do
      before { post_locations(query: "") }

      include_examples "a JSON:API error response",
                       status: 422,
                       title: "Unprocessable Entity",
                       pointer: "/data/attributes/query"

      it "uses 'query is required' as the detail" do
        expect(json[:errors][0][:detail]).to eq("Query is required")
      end
    end

    context "whitespace-only query" do
      before { post_locations(query: "   ") }

      it "returns 422 with 'query is required'" do
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json[:errors][0][:detail]).to eq("Query is required")
      end
    end

    context "null query" do
      before { post_locations(query: nil) }

      it "returns 422 with 'query is required'" do
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json[:errors][0][:detail]).to eq("Query is required")
      end
    end

    context "non-string query (integer)" do
      before { post_locations(query: 12_345) }

      it "returns 422 with 'query is required'" do
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json[:errors][0][:detail]).to eq("Query is required")
      end
    end

    context "parser-rejected query (gibberish)" do
      before { post_locations(query: "hello world") }

      it "returns 422" do
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "has a non-empty parser detail and a query pointer" do
        expect(json[:errors][0][:detail]).to be_a(String)
        expect(json[:errors][0][:detail]).not_to be_empty
        expect(json[:errors][0][:source]).to eq(pointer: "/data/attributes/query")
      end
    end

    context "parser-rejected query (unsupported scheme)" do
      before { post_locations(query: "ftp://example.com") }

      it "returns 422 with a pointer" do
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json[:errors][0][:source]).to eq(pointer: "/data/attributes/query")
      end
    end

    context "DNS resolution failure" do
      before do
        allow(Geolocation::HostResolver).to receive(:call) do |input|
          input.error = "Could not resolve host"
          input
        end

        post_locations(query: "https://nope.invalid")
      end

      it "returns 422 with the resolver's error detail" do
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json[:errors][0][:detail]).to eq("Could not resolve host")
      end
    end

    context "DNS timeout" do
      before do
        allow(Geolocation::HostResolver).to receive(:call) do |input|
          input.error = "DNS lookup timed out"
          input
        end

        post_locations(query: "https://slow.invalid")
      end

      it "returns 422" do
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json[:errors][0][:detail]).to eq("DNS lookup timed out")
      end
    end

    context "provider rate-limited" do
      before do
        allow(Rails.logger).to receive(:warn)
        provider = FakeProvider.new(
          raise_error: Geolocation::Providers::Base::RateLimitError.new("monthly limit reached")
        )
        with_provider(provider) { post_locations(query: "8.8.8.8") }
      end

      it "returns 422" do
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "masks the provider error but logs the real reason as a warning" do
        expect(json[:errors][0][:title]).to eq("Unprocessable Entity")
        expect(json[:errors][0][:detail]).to eq(Geolocation::Lookup::GENERIC_ERROR_MESSAGE)
        expect(Rails.logger).to have_received(:warn).with(/RateLimitError.*monthly limit reached/)
      end

      include_examples "a JSON:API error response", status: 422, title: "Unprocessable Entity"
    end

    context "provider transport failure" do
      before do
        allow(Rails.logger).to receive(:warn)
        provider = FakeProvider.new(
          raise_error: Geolocation::Providers::Base::TransportError.new("read timed out")
        )
        with_provider(provider) { post_locations(query: "8.8.8.8") }
      end

      it "returns 422" do
        expect(response).to have_http_status(:unprocessable_entity)
      end

      it "masks the provider error but logs the real reason as a warning" do
        expect(json[:errors][0][:detail]).to eq(Geolocation::Lookup::GENERIC_ERROR_MESSAGE)
        expect(Rails.logger).to have_received(:warn).with(/TransportError.*read timed out/)
      end

      include_examples "a JSON:API error response", status: 422, title: "Unprocessable Entity"
    end

    context "provider response error" do
      before do
        allow(Rails.logger).to receive(:warn)
        provider = FakeProvider.new(
          raise_error: Geolocation::Providers::Base::ResponseError.new("invalid access key")
        )
        with_provider(provider) { post_locations(query: "8.8.8.8") }
      end

      it "returns 422 with a masked detail and logs the real reason" do
        expect(response).to have_http_status(:unprocessable_entity)
        expect(json[:errors][0][:detail]).to eq(Geolocation::Lookup::GENERIC_ERROR_MESSAGE)
        expect(Rails.logger).to have_received(:warn).with(/ResponseError.*invalid access key/)
      end
    end
  end

  # ----- GET -----
  describe "GET /api/v1/locations/:ip" do
    context "existing IPv4 record" do
      before do
        Location.create!(ip: "8.8.8.8", country_code: "US")
        get "/api/v1/locations/8.8.8.8"
      end

      it "returns 200" do
        expect(response).to have_http_status(:ok)
      end

      include_examples "a JSON:API success response"
    end

    context "existing IPv6 record (raw path)" do
      before do
        Location.create!(ip: "2001:db8::1", country_code: "US")
        get "/api/v1/locations/2001:db8::1"
      end

      it "returns 200" do
        expect(response).to have_http_status(:ok)
      end
    end

    context "existing IPv6 record (URL-encoded path)" do
      before do
        Location.create!(ip: "2001:db8::1", country_code: "US")
        get "/api/v1/locations/2001%3Adb8%3A%3A1"
      end

      it "returns 200 and resolves to the same record" do
        expect(response).to have_http_status(:ok)
        expect(json[:data][:id]).to eq(Location.last.ip.to_s)
      end
    end

    context "non-existent ip" do
      before { get "/api/v1/locations/203.0.113.42" }

      it "returns 404" do
        expect(response).to have_http_status(:not_found)
      end

      it "details the missing ip" do
        expect(json[:errors][0][:detail]).to include("203.0.113.42")
      end

      include_examples "a JSON:API error response", status: 404, title: "Not Found"
    end

    context "malformed ip in path" do
      before { get "/api/v1/locations/not-an-ip" }

      it "returns 404 (not 500)" do
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  # ----- DELETE -----
  describe "DELETE /api/v1/locations/:ip" do
    context "existing record" do
      before { Location.create!(ip: "8.8.8.8") }

      it "returns 204 with an empty body" do
        delete "/api/v1/locations/8.8.8.8"
        expect(response).to have_http_status(:no_content)
        expect(response.body).to be_empty
      end

      it "removes the row from the database" do
        delete "/api/v1/locations/8.8.8.8"
        expect(Location.find_by(ip: "8.8.8.8")).to be_nil
      end
    end

    context "non-existent record" do
      before { delete "/api/v1/locations/203.0.113.42" }

      it "returns 404" do
        expect(response).to have_http_status(:not_found)
      end

      include_examples "a JSON:API error response", status: 404, title: "Not Found"
    end

    context "called twice" do
      before { Location.create!(ip: "1.1.1.1") }

      it "returns 204 then 404" do
        delete "/api/v1/locations/1.1.1.1"
        expect(response).to have_http_status(:no_content)

        delete "/api/v1/locations/1.1.1.1"
        expect(response).to have_http_status(:not_found)
      end
    end
  end

  # ----- ACCESS_KEY gate -----
  describe "ACCESS_KEY gate" do
    context "when ACCESS_KEY is unset" do
      it "lets requests through without an Authorization header" do
        with_access_key(nil) do
          Location.create!(ip: "8.8.8.8")
          get "/api/v1/locations/8.8.8.8"
          expect(response).to have_http_status(:ok)
        end
      end
    end

    context "when ACCESS_KEY is an empty string" do
      it "is treated as unset" do
        with_access_key("") do
          Location.create!(ip: "8.8.8.8")
          get "/api/v1/locations/8.8.8.8"
          expect(response).to have_http_status(:ok)
        end
      end
    end

    context "when ACCESS_KEY is set" do
      around { |ex| with_access_key("letmein") { ex.run } }

      context "GET without Authorization header" do
        before { get "/api/v1/locations/8.8.8.8" }

        it "returns 404 with an empty body" do
          expect(response).to have_http_status(:not_found)
          expect(response.body).to be_empty
        end
      end

      context "GET with wrong bearer token" do
        before { get "/api/v1/locations/8.8.8.8", headers: bearer_headers("wrong") }

        it "returns 404 with an empty body" do
          expect(response).to have_http_status(:not_found)
          expect(response.body).to be_empty
        end
      end

      context "GET with a non-Bearer scheme" do
        before { get "/api/v1/locations/8.8.8.8", headers: { "Authorization" => "Basic bGV0bWVpbg==" } }

        it "returns 404 with an empty body" do
          expect(response).to have_http_status(:not_found)
          expect(response.body).to be_empty
        end
      end

      context "GET with the correct bearer token" do
        before do
          Location.create!(ip: "8.8.8.8")
          get "/api/v1/locations/8.8.8.8", headers: bearer_headers("letmein")
        end

        it "returns 200" do
          expect(response).to have_http_status(:ok)
        end
      end

      context "POST without Authorization header" do
        before { post_locations(query: "8.8.8.8") }

        it "returns 404 with an empty body" do
          expect(response).to have_http_status(:not_found)
          expect(response.body).to be_empty
        end
      end

      context "POST with the correct bearer token" do
        it "returns 201" do
          with_provider(FakeProvider.new(geo_data: google_geo)) do
            post_locations(query: "8.8.8.8", extra_headers: bearer_headers("letmein"))
            expect(response).to have_http_status(:created)
          end
        end
      end

      context "DELETE without Authorization header" do
        before do
          Location.create!(ip: "8.8.8.8")
          delete "/api/v1/locations/8.8.8.8"
        end

        it "returns 404 with an empty body" do
          expect(response).to have_http_status(:not_found)
          expect(response.body).to be_empty
        end
      end

      context "DELETE with the correct bearer token" do
        before do
          Location.create!(ip: "8.8.8.8")
          delete "/api/v1/locations/8.8.8.8", headers: bearer_headers("letmein")
        end

        it "returns 204" do
          expect(response).to have_http_status(:no_content)
        end
      end
    end
  end
end
