module Geolocation
  GeoData = Data.define(
    :ip,
    :country_code,
    :country_name,
    :region_code,
    :region_name,
    :city,
    :zip,
    :latitude,
    :longitude,
    :time_zone,
    :continent_code
  )
end
