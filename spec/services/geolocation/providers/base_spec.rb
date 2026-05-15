require "rails_helper"

RSpec.describe Geolocation::Providers::Base do
  describe "#fetch" do
    it "raises NotImplementedError on the base class" do
      expect {
        described_class.new.fetch(Object.new)
      }.to raise_error(NotImplementedError, /must implement #fetch/)
    end

    it "works when a subclass implements it" do
      subclass = Class.new(described_class) do
        def fetch(_input)
          :ok
        end
      end

      expect(subclass.new.fetch(nil)).to eq(:ok)
    end
  end

  describe "error hierarchy" do
    it "defines Error as a StandardError" do
      expect(described_class::Error.ancestors).to include(StandardError)
    end

    it "defines ConfigurationError as an Error" do
      expect(described_class::ConfigurationError.ancestors).to include(described_class::Error)
    end

    it "defines TransportError as an Error" do
      expect(described_class::TransportError.ancestors).to include(described_class::Error)
    end

    it "defines ResponseError as an Error" do
      expect(described_class::ResponseError.ancestors).to include(described_class::Error)
    end

    it "defines RateLimitError as a ResponseError" do
      expect(described_class::RateLimitError.ancestors).to include(described_class::ResponseError)
    end

    it "lets a generic rescue ResponseError catch RateLimitError" do
      caught = nil
      begin
        raise described_class::RateLimitError, "rate limited"
      rescue described_class::ResponseError => e
        caught = e
      end

      expect(caught).to be_a(described_class::RateLimitError)
    end

    it "lets a generic rescue Error catch every subclass" do
      [
        described_class::ConfigurationError,
        described_class::TransportError,
        described_class::ResponseError,
        described_class::RateLimitError
      ].each do |klass|
        caught = nil
        begin
          raise klass, "boom"
        rescue described_class::Error => e
          caught = e
        end

        expect(caught).to be_a(klass)
      end
    end
  end
end
