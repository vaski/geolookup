module Locations
  module IpAction
    extend ActiveSupport::Concern

    class_methods do
      def call(ip:)
        new(ip).call
      end
    end

    def initialize(ip)
      @ip = ip
    end

    private

    def fetch_location
      return nil unless parseable_ip?
      Location.find_by(ip: @ip)
    end

    def parseable_ip?
      IPAddr.new(@ip.to_s)
      true
    rescue IPAddr::Error
      false
    end

    def not_found
      Result.new(
        body: LocationSerializer.render_errors(
          status: 404,
          title: "Not Found",
          detail: "No location found for IP #{@ip}"
        ),
        status: 404
      )
    end
  end
end
