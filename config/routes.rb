Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    namespace :v1 do
      resources :locations,
        only: %i[create show destroy],
        param: :ip,
        constraints: { ip: %r{[^/]+} }
    end
  end
end
