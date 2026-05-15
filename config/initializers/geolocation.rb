Rails.application.config.after_initialize do
  if Rails.env.test?
    api_key = ENV.fetch("IPSTACK_API_KEY", "test-dummy-key")
  else
    api_key = ENV["IPSTACK_API_KEY"]
    if api_key.nil? || api_key.strip.empty?
      raise Geolocation::Providers::Base::ConfigurationError,
            "IPSTACK_API_KEY is not set. Set it in your environment before booting."
    end
  end

  Geolocation.provider = Geolocation::Providers::Ipstack.new(api_key: api_key)
end
