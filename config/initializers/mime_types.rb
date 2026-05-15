Mime::Type.register "application/vnd.api+json", :jsonapi

ActionDispatch::Request.parameter_parsers[:jsonapi] = ->(raw_post) do
  ActiveSupport::JSON.decode(raw_post)
end
