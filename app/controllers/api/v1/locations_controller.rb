module Api
  module V1
    class LocationsController < ApplicationController
      JSONAPI_MEDIA_TYPE = "application/vnd.api+json".freeze

      def create
        render_result(Locations::Create.call(query: extract_query))
      end

      def show
        render_result(Locations::Show.call(ip: params[:ip]))
      end

      def destroy
        render_result(Locations::Destroy.call(ip: params[:ip]))
      end

      private

      def extract_query
        params.dig(:data, :attributes, :query)
      end

      def render_result(result)
        if result.body.nil?
          head result.status
        else
          render json: result.body, status: result.status, content_type: JSONAPI_MEDIA_TYPE
        end
      end
    end
  end
end
