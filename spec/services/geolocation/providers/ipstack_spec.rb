require "rails_helper"

RSpec.describe Geolocation::Providers::Ipstack do
  class FakeHttp
    def initialize(body: nil, error: nil)
      @body = body
      @error = error
    end

    def fetch(_uri, timeout:)
      raise @error if @error
      @body
    end
  end

  class CapturingHttp
    attr_reader :uri, :timeout

    def initialize(body:)
      @body = body
    end

    def fetch(uri, timeout:)
      @uri = uri
      @timeout = timeout
      @body
    end
  end

  FULL_RESPONSE_BODY = <<~JSON.freeze
    {
      "ip": "2001:4860:7:1724::f7",
      "type": "ipv6",
      "continent_code": "EU",
      "continent_name": "Europe",
      "country_code": "PL",
      "country_name": "Poland",
      "region_code": "PL-14",
      "region_name": "Mazowieckie",
      "city": "Warszawa",
      "zip": "00-510",
      "latitude": 52.2296981811523,
      "longitude": 21.0121994018555,
      "time_zone": {
        "id": "Europe/Warsaw",
        "current_time": "2026-05-15T09:42:48+02:00",
        "gmt_offset": 7200,
        "code": "CEST",
        "is_daylight_saving": true
      },
      "currency": { "code": "PLN" },
      "connection": { "asn": 15169, "isp": "Google" }
    }
  JSON

  def ipv4_input(ip: "8.8.8.8")
    Geolocation::Input.new(kind: :ipv4, value: ip, host: ip, ip: ip)
  end

  def ipv6_input(ip: "2001:4860:7:1724::f7")
    Geolocation::Input.new(kind: :ipv6, value: ip, host: ip, ip: ip)
  end

  describe "#fetch" do
    describe "happy path" do
      it "maps a full ipstack response to a GeoData with the eleven fields" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: FULL_RESPONSE_BODY))

        geo = provider.fetch(ipv6_input)

        expect(geo).to be_a(Geolocation::GeoData)
        expect(geo.ip).to eq("2001:4860:7:1724::f7")
        expect(geo.country_code).to eq("PL")
        expect(geo.country_name).to eq("Poland")
        expect(geo.region_code).to eq("PL-14")
        expect(geo.region_name).to eq("Mazowieckie")
        expect(geo.city).to eq("Warszawa")
        expect(geo.zip).to eq("00-510")
        expect(geo.latitude).to eq(52.2296981811523)
        expect(geo.longitude).to eq(21.0121994018555)
        expect(geo.time_zone).to eq("Europe/Warsaw")
        expect(geo.continent_code).to eq("EU")
      end

      it "uses the requested IP, not the value echoed by ipstack" do
        body = '{"ip":"echoed-ip","country_code":"US"}'
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: body))

        geo = provider.fetch(ipv4_input(ip: "8.8.8.8"))

        expect(geo.ip).to eq("8.8.8.8")
      end
    end

    describe "sparse response" do
      it "leaves missing fields nil, including nested time_zone" do
        body = '{"country_code":"US","country_name":"United States","city":"Mountain View"}'
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: body))

        geo = provider.fetch(ipv4_input)

        expect(geo.country_code).to eq("US")
        expect(geo.country_name).to eq("United States")
        expect(geo.city).to eq("Mountain View")
        expect(geo.time_zone).to be_nil
        expect(geo.continent_code).to be_nil
        expect(geo.region_code).to be_nil
      end
    end

    describe "provider error responses" do
      it "raises ResponseError on code 101 with the info message" do
        body = '{"success":false,"error":{"code":101,"type":"invalid_access_key","info":"You have not supplied a valid API Access Key."}}'
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: body))

        expect {
          provider.fetch(ipv4_input)
        }.to raise_error(described_class::ResponseError, /valid API Access Key/)
      end

      it "raises RateLimitError on code 104" do
        body = '{"success":false,"error":{"code":104,"type":"usage_limit_reached","info":"Your monthly usage limit has been reached."}}'
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: body))

        expect {
          provider.fetch(ipv4_input)
        }.to raise_error(described_class::RateLimitError, /monthly usage limit/)
      end

      it "lets a rescue ResponseError catch RateLimitError" do
        body = '{"success":false,"error":{"code":104,"info":"limit"}}'
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: body))

        caught = nil
        begin
          provider.fetch(ipv4_input)
        rescue described_class::ResponseError => e
          caught = e
        end

        expect(caught).to be_a(described_class::RateLimitError)
      end

      it "raises plain ResponseError on other codes (e.g. 105), not RateLimitError" do
        body = '{"success":false,"error":{"code":105,"type":"https_access_restricted","info":"Access Restricted - Your access plan does not support HTTPS."}}'
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: body))

        caught = nil
        begin
          provider.fetch(ipv4_input)
        rescue described_class::ResponseError => e
          caught = e
        end

        expect(caught).to be_a(described_class::ResponseError)
        expect(caught).not_to be_a(described_class::RateLimitError)
        expect(caught.message).to match(/HTTPS/)
      end
    end

    describe "transport errors" do
      it "maps Net::ReadTimeout to TransportError with 'request timed out'" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(error: Net::ReadTimeout))

        expect {
          provider.fetch(ipv4_input)
        }.to raise_error(described_class::TransportError, "request timed out")
      end

      it "maps Net::OpenTimeout to TransportError with 'request timed out'" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(error: Net::OpenTimeout))

        expect {
          provider.fetch(ipv4_input)
        }.to raise_error(described_class::TransportError, "request timed out")
      end

      it "maps Timeout::Error to TransportError with 'request timed out'" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(error: Timeout::Error))

        expect {
          provider.fetch(ipv4_input)
        }.to raise_error(described_class::TransportError, "request timed out")
      end

      it "maps SocketError to TransportError with 'network error:' prefix" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(error: SocketError))

        expect {
          provider.fetch(ipv4_input)
        }.to raise_error(described_class::TransportError, /\Anetwork error:/)
      end

      it "maps Errno::ECONNREFUSED to TransportError" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(error: Errno::ECONNREFUSED))

        expect {
          provider.fetch(ipv4_input)
        }.to raise_error(described_class::TransportError, /\Anetwork error:/)
      end

      it "maps malformed JSON to TransportError with 'invalid response body'" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: "<html>500</html>"))

        expect {
          provider.fetch(ipv4_input)
        }.to raise_error(described_class::TransportError, "invalid response body")
      end
    end

    describe "input guards" do
      it "raises ArgumentError when input is nil" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: "{}"))

        expect {
          provider.fetch(nil)
        }.to raise_error(ArgumentError, /Geolocation::Input/)
      end

      it "raises ArgumentError when input is invalid" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: "{}"))
        bad = Geolocation::Input.new(error: "can't be blank")

        expect {
          provider.fetch(bad)
        }.to raise_error(ArgumentError, /must be valid/)
      end

      it "raises ArgumentError when input has no ip" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(body: "{}"))
        no_ip = Geolocation::Input.new(kind: :url, value: "https://example.com", host: "example.com")

        expect {
          provider.fetch(no_ip)
        }.to raise_error(ArgumentError, /must have an ip/)
      end
    end

    describe "URL construction" do
      it "builds http://api.ipstack.com/{ip}?access_key=...&output=json by default" do
        http = CapturingHttp.new(body: "{}")
        provider = described_class.new(api_key: "test-key", http_client: http)

        provider.fetch(ipv4_input(ip: "8.8.8.8"))

        expect(http.uri.to_s).to eq("http://api.ipstack.com/8.8.8.8?access_key=test-key&output=json")
      end

      it "passes the configured timeout to the http client" do
        http = CapturingHttp.new(body: "{}")
        provider = described_class.new(api_key: "test-key", timeout: 9, http_client: http)

        provider.fetch(ipv4_input)

        expect(http.timeout).to eq(9)
      end

      it "honors a custom base_url" do
        http = CapturingHttp.new(body: "{}")
        provider = described_class.new(api_key: "k", base_url: "https://api.ipstack.com", http_client: http)

        provider.fetch(ipv4_input(ip: "1.1.1.1"))

        expect(http.uri.to_s).to eq("https://api.ipstack.com/1.1.1.1?access_key=k&output=json")
      end
    end

    describe "unexpected exceptions" do
      it "lets non-network exceptions propagate (no rescue StandardError)" do
        provider = described_class.new(api_key: "test-key", http_client: FakeHttp.new(error: ArgumentError))

        expect {
          provider.fetch(ipv4_input)
        }.to raise_error(ArgumentError)
      end
    end
  end
end
