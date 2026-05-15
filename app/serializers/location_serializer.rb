class LocationSerializer
  ATTRIBUTES = %i[
    country_code
    country_name
    region_code
    region_name
    city
    zip
    latitude
    longitude
    time_zone
    continent_code
    created_at
    updated_at
  ].freeze

  def self.render(location)
    new(location).render
  end

  def self.render_errors(status:, title:, detail:, pointer: nil)
    error = { status: status.to_s, title: title, detail: detail }
    error[:source] = { pointer: pointer } if pointer
    { errors: [ error ] }
  end

  def initialize(location)
    @location = location
  end

  def render
    ip_string = @location.ip.to_s
    self_link = "/api/v1/locations/#{ip_string}"

    {
      data: {
        type: "locations",
        id: ip_string,
        attributes: {
          ip: ip_string,
          **ATTRIBUTES.index_with { |attr| @location.public_send(attr) }
        },
        links: { self: self_link }
      },
      links: { self: self_link }
    }
  end
end
