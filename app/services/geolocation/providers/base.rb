module Geolocation
  module Providers
    class Base
      class Error < StandardError; end
      class ConfigurationError < Error; end
      class TransportError < Error; end
      class ResponseError < Error; end
      class RateLimitError < ResponseError; end

      def fetch(_input)
        raise NotImplementedError, "#{self.class} must implement #fetch"
      end
    end
  end
end
