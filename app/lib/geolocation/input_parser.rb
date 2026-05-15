require "ipaddr"
require "uri"

module Geolocation
  class InputParser
    ALLOWED_URL_SCHEMES = %w[http https].freeze
    DEFAULT_SCHEME = "https".freeze
    MAX_INPUT_LENGTH = 2_048

    HOST_REGEX = /\A[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}\z/
    SCHEME_REGEX = /\A([a-zA-Z][a-zA-Z0-9+]*):/

    def self.call(raw)
      new(raw).call
    end

    def initialize(raw)
      @raw = raw
    end

    def call
      return Input.new(error: "Can't be blank") unless @raw.is_a?(String)

      stripped = @raw.strip
      return Input.new(error: "Can't be blank") if stripped.empty?
      return Input.new(error: "Is too long (max #{MAX_INPUT_LENGTH} chars)") if stripped.length > MAX_INPUT_LENGTH

      parse_ip(stripped) ||
        parse_url(stripped) ||
        Input.new(error: "Is not a valid IP or URL")
    end

    private

    def parse_ip(string)
      ip = IPAddr.new(string)
      kind = ip.ipv6? ? :ipv6 : :ipv4
      Input.new(kind: kind, value: ip.to_s, host: ip.to_s, ip: ip.to_s)
    rescue IPAddr::Error
      nil
    end

    def parse_url(string)
      scheme = extract_scheme(string)

      if scheme
        unless ALLOWED_URL_SCHEMES.include?(scheme)
          return Input.new(error: "Scheme #{scheme.inspect} is not supported")
        end
        normalised = string
      else
        normalised = "#{DEFAULT_SCHEME}://#{string}"
      end

      uri = URI.parse(normalised)
      return nil unless uri.host && valid_host?(uri.host)

      Input.new(kind: :url, value: normalised, host: uri.host, ip: ip_from_host(uri.host))
    rescue URI::InvalidURIError
      nil
    end

    def ip_from_host(host)
      bare = host.delete_prefix("[").delete_suffix("]")
      IPAddr.new(bare).to_s
    rescue IPAddr::Error
      nil
    end

    def extract_scheme(string)
      match = string.match(SCHEME_REGEX)
      match && match[1].downcase
    end

    def valid_host?(host)
      bare = host.delete_prefix("[").delete_suffix("]")
      return true if parses_as_ipaddr?(bare)
      return false if bare.match?(/\A[\d.]+\z/)

      host.match?(HOST_REGEX)
    end

    def parses_as_ipaddr?(string)
      IPAddr.new(string)
      true
    rescue IPAddr::Error
      false
    end
  end
end
