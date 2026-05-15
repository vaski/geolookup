require "rails_helper"

RSpec.describe Geolocation do
  around(:each) do |example|
    original = described_class.provider
    example.run
    described_class.provider = original
  end

  describe ".provider" do
    it "is set by the initializer to a provider that satisfies the Base contract" do
      expect(described_class.provider).to be_a(Geolocation::Providers::Base)
    end

    it "can be reassigned" do
      fake = Object.new
      described_class.provider = fake

      expect(described_class.provider).to equal(fake)
    end

    it "can be set to nil" do
      described_class.provider = nil

      expect(described_class.provider).to be_nil
    end
  end
end
