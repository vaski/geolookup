require "net/http"
require "uri"
require "json"
require "socket"
require "timeout"

module Geolocation
  module Providers
    class Ipstack < Base
      DEFAULT_BASE_URL = "http://api.ipstack.com"
      DEFAULT_TIMEOUT_SECONDS = 5
      RATE_LIMIT_CODE = 104

      class HttpClient
        def fetch(uri, timeout:)
          Net::HTTP.start(
            uri.hostname,
            uri.port,
            use_ssl: uri.scheme == "https",
            open_timeout: timeout,
            read_timeout: timeout
          ) do |http|
            http.request(Net::HTTP::Get.new(uri.request_uri)).body
          end
        end
      end

      def initialize(api_key:, base_url: DEFAULT_BASE_URL, timeout: DEFAULT_TIMEOUT_SECONDS, http_client: HttpClient.new)
        @api_key = api_key
        @base_url = base_url
        @timeout = timeout
        @http_client = http_client
      end

      def fetch(input)
        raise ArgumentError, "input must be a Geolocation::Input" unless input.is_a?(Geolocation::Input)
        raise ArgumentError, "input must be valid" unless input.valid?
        raise ArgumentError, "input must have an ip" unless input.has_ip?

        body = perform_request(input.ip)
        parsed = parse_json(body)

        raise_provider_error(parsed["error"]) if parsed["success"] == false

        build_geo_data(parsed, input.ip)
      end

      private

      def perform_request(ip)
        uri = build_uri(ip)
        @http_client.fetch(uri, timeout: @timeout)
      rescue Net::OpenTimeout, Net::ReadTimeout, Timeout::Error
        raise TransportError, "request timed out"
      rescue SocketError, Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH => e
        raise TransportError, "network error: #{e.message}"
      end

      def build_uri(ip)
        uri = URI.parse("#{@base_url}/#{ip}")
        uri.query = URI.encode_www_form(access_key: @api_key, output: "json")
        uri
      end

      def parse_json(body)
        JSON.parse(body)
      rescue JSON::ParserError
        raise TransportError, "invalid response body"
      end

      def raise_provider_error(error_obj)
        info = error_obj.is_a?(Hash) ? error_obj["info"] : nil
        code = error_obj.is_a?(Hash) ? error_obj["code"] : nil
        message = info || "ipstack returned an error"

        raise RateLimitError, message if code == RATE_LIMIT_CODE
        raise ResponseError, message
      end

      def build_geo_data(parsed, ip)
        Geolocation::GeoData.new(
          ip: ip,
          country_code: parsed["country_code"],
          country_name: parsed["country_name"],
          region_code: parsed["region_code"],
          region_name: parsed["region_name"],
          city: parsed["city"],
          zip: parsed["zip"],
          latitude: parsed["latitude"],
          longitude: parsed["longitude"],
          time_zone: parsed.dig("time_zone", "id"),
          continent_code: parsed["continent_code"]
        )
      end
    end
  end
end
