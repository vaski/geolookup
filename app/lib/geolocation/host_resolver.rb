require "resolv"
require "timeout"
require "socket"

module Geolocation
  class HostResolver
    DEFAULT_TIMEOUT_SECONDS = 2
    RESOLUTION_ERROR = "Could not resolve host"
    TIMEOUT_ERROR = "DNS lookup timed out"

    def self.call(input, **opts)
      new(input, **opts).call
    end

    def initialize(input, resolver: Resolv, timeout: DEFAULT_TIMEOUT_SECONDS)
      @input = input
      @resolver = resolver
      @timeout = timeout
    end

    def call
      return @input if @input.has_ip?
      return @input unless @input.valid?
      return @input unless @input.url?

      resolve
      @input
    end

    private

    def resolve
      # Timeout.timeout is safe here: Resolv.getaddress is pure Ruby with no
      # shared state or connections to leave in a bad place. If we ever swap
      # the resolver for something stateful (e.g. a persistent connection
      # pool), revisit this.
      address = Timeout.timeout(@timeout) { @resolver.getaddress(@input.host) }
      @input.ip = address
    rescue Resolv::ResolvTimeout, Timeout::Error
      @input.error = TIMEOUT_ERROR
    rescue Resolv::ResolvError, SocketError
      @input.error = RESOLUTION_ERROR
    end
  end
end
