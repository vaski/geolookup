module Locations
  class Destroy
    include IpAction

    def call
      location = fetch_location
      return not_found if location.nil?

      location.destroy!
      Result.new(body: nil, status: :no_content)
    end
  end
end
