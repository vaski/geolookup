module Locations
  class Create
    def self.call(query:)
      new(query).call
    end

    def initialize(query)
      @query = query
    end

    def call
      return missing_query_error if blank_query?

      input = Geolocation::InputParser.call(@query)
      return validation_error(input.error) unless input.valid?

      Geolocation::HostResolver.call(input)
      return validation_error(input.error) unless input.valid?

      if (existing = Location.find_by(ip: input.ip))
        return success(existing, cached: true)
      end

      Geolocation::Lookup.call(input)
      return validation_error(input.error) unless input.valid?

      record = create_or_find(input.geo_data)
      success(record, cached: false)
    end

    private

    def blank_query?
      !@query.is_a?(String) || @query.strip.empty?
    end

    # Two concurrent POSTs for the same IP can both pass the cache check
    # above and both reach this method. The DB unique constraint on
    # `locations.ip` catches the loser; we re-find the row the winner
    # inserted.
    def create_or_find(geo_data)
      Location.create!(geo_data.to_h)
    rescue ActiveRecord::RecordNotUnique
      Location.find_by!(ip: geo_data.ip)
    end

    def success(location, cached:)
      Result.new(
        body: LocationSerializer.render(location),
        status: cached ? :ok : :created
      )
    end

    def missing_query_error
      error(422, "Unprocessable Entity", "Query is required")
    end

    def validation_error(detail)
      error(422, "Unprocessable Entity", detail)
    end

    def error(status, title, detail)
      Result.new(
        body: LocationSerializer.render_errors(
          status: status,
          title: title,
          detail: detail,
          pointer: "/data/attributes/query"
        ),
        status: status
      )
    end
  end
end
