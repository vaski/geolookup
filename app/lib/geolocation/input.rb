module Geolocation
  class Input
    KINDS = %i[ipv4 ipv6 url].freeze

    attr_reader :kind, :value, :host
    attr_accessor :ip, :error, :geo_data

    def initialize(kind: nil, value: nil, host: nil, ip: nil, error: nil, geo_data: nil)
      @kind = kind
      @value = value
      @host = host
      @ip = ip
      @error = error
      @geo_data = geo_data
    end

    def valid?
      error.nil?
    end

    def ipv4?
      kind == :ipv4
    end

    def ipv6?
      kind == :ipv6
    end

    def ip_kind?
      ipv4? || ipv6?
    end

    def url?
      kind == :url
    end

    def has_ip?
      !ip.nil? && !ip.to_s.empty?
    end

    def to_h
      { kind:, value:, host:, ip:, error:, geo_data: }
    end

    def ==(other)
      other.is_a?(Input) && to_h == other.to_h
    end
    alias eql? ==

    def hash
      to_h.hash
    end

    def inspect
      return "#<Geolocation::Input error=#{error.inspect}>" unless valid?

      fields = { kind:, host:, ip:, value: }.compact
      "#<Geolocation::Input #{fields.map { |k, v| "#{k}=#{v.inspect}" }.join(' ')}>"
    end
  end
end
