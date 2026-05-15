class ApplicationController < ActionController::API
  before_action :authenticate_access_key!

  private

  def authenticate_access_key!
    expected = ENV["ACCESS_KEY"]
    return if expected.nil? || expected.empty?

    provided = request.authorization.to_s[/\ABearer (.+)\z/, 1].to_s
    return if ActiveSupport::SecurityUtils.secure_compare(provided, expected)

    head :not_found
  end
end
