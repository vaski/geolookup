module Geolocation
  class Lookup
    def self.call(input)
      new(input).call
    end

    def initialize(input)
      @input = input
    end

    GENERIC_ERROR_MESSAGE = "Geolocation lookup is temporarily unavailable. Please try again later.".freeze

    def call
      return @input unless @input.valid?
      return @input unless @input.has_ip?

      @input.geo_data = Geolocation.provider.fetch(@input)
      @input
    rescue Providers::Base::RateLimitError,
           Providers::Base::TransportError,
           Providers::Base::ResponseError => e
      Rails.logger.warn("[Geolocation::Lookup] #{e.class}: #{e.message} (ip=#{@input.ip})")
      @input.error = GENERIC_ERROR_MESSAGE
      @input
    end
  end
end
