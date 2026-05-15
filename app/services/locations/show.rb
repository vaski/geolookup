module Locations
  class Show
    include IpAction

    def call
      location = fetch_location
      return not_found if location.nil?

      Result.new(
        body: LocationSerializer.render(location),
        status: :ok
      )
    end
  end
end
