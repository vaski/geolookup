require "rails_helper"

RSpec.describe Geolocation::HostResolver do
  class FakeResolver
    def initialize(address: nil, error: nil)
      @address = address
      @error = error
    end

    def getaddress(_host)
      raise @error if @error
      @address
    end
  end

  class SleepingResolver
    def initialize(seconds)
      @seconds = seconds
    end

    def getaddress(_host)
      sleep(@seconds)
      "should.not.return"
    end
  end

  class ExplodingResolver
    def getaddress(_host)
      raise "should not be called"
    end
  end

  describe ".call" do
    describe "happy path" do
      it "resolves a URL input's host and assigns the address to ip" do
        input = Geolocation::Input.new(kind: :url, value: "https://example.com", host: "example.com")
        resolver = FakeResolver.new(address: "93.184.216.34")

        described_class.call(input, resolver: resolver)

        expect(input).to be_valid
        expect(input.ip).to eq("93.184.216.34")
        expect(input.has_ip?).to be(true)
      end

      it "returns the same Input instance it was given" do
        input = Geolocation::Input.new(kind: :url, host: "example.com")
        resolver = FakeResolver.new(address: "1.2.3.4")

        result = described_class.call(input, resolver: resolver)

        expect(result).to equal(input)
      end
    end

    describe "early returns" do
      it "does not call the resolver when input already has an IPv4 ip" do
        input = Geolocation::Input.new(kind: :ipv4, value: "8.8.8.8", host: "8.8.8.8", ip: "8.8.8.8")

        expect {
          described_class.call(input, resolver: ExplodingResolver.new)
        }.not_to raise_error

        expect(input.ip).to eq("8.8.8.8")
        expect(input).to be_valid
      end

      it "does not call the resolver when input already has an IPv6 ip" do
        input = Geolocation::Input.new(kind: :ipv6, value: "::1", host: "::1", ip: "::1")

        expect {
          described_class.call(input, resolver: ExplodingResolver.new)
        }.not_to raise_error

        expect(input.ip).to eq("::1")
        expect(input).to be_valid
      end

      it "does not call the resolver when input is already invalid" do
        input = Geolocation::Input.new(error: "can't be blank")

        expect {
          described_class.call(input, resolver: ExplodingResolver.new)
        }.not_to raise_error

        expect(input.error).to eq("can't be blank")
        expect(input.ip).to be_nil
      end

      it "does not call the resolver when kind is not :url" do
        input = Geolocation::Input.new(kind: nil, host: "example.com")

        expect {
          described_class.call(input, resolver: ExplodingResolver.new)
        }.not_to raise_error

        expect(input.ip).to be_nil
        expect(input).to be_valid
      end
    end

    describe "resolver errors" do
      it "maps Resolv::ResolvError to RESOLUTION_ERROR" do
        input = Geolocation::Input.new(kind: :url, value: "https://nope.invalid", host: "nope.invalid")
        resolver = FakeResolver.new(error: Resolv::ResolvError)

        described_class.call(input, resolver: resolver)

        expect(input).not_to be_valid
        expect(input.error).to eq(described_class::RESOLUTION_ERROR)
        expect(input.ip).to be_nil
      end

      it "maps Resolv::ResolvTimeout to TIMEOUT_ERROR" do
        input = Geolocation::Input.new(kind: :url, host: "example.com")
        resolver = FakeResolver.new(error: Resolv::ResolvTimeout)

        described_class.call(input, resolver: resolver)

        expect(input).not_to be_valid
        expect(input.error).to eq(described_class::TIMEOUT_ERROR)
        expect(input.ip).to be_nil
      end

      it "maps Timeout::Error to TIMEOUT_ERROR" do
        input = Geolocation::Input.new(kind: :url, host: "example.com")
        resolver = FakeResolver.new(error: Timeout::Error)

        described_class.call(input, resolver: resolver)

        expect(input).not_to be_valid
        expect(input.error).to eq(described_class::TIMEOUT_ERROR)
      end

      it "maps SocketError to RESOLUTION_ERROR" do
        input = Geolocation::Input.new(kind: :url, host: "example.com")
        resolver = FakeResolver.new(error: SocketError)

        described_class.call(input, resolver: resolver)

        expect(input).not_to be_valid
        expect(input.error).to eq(described_class::RESOLUTION_ERROR)
      end
    end

    describe "real timeout enforcement" do
      it "produces TIMEOUT_ERROR when the resolver outlasts the timeout" do
        input = Geolocation::Input.new(kind: :url, host: "example.com")
        resolver = SleepingResolver.new(1)

        described_class.call(input, resolver: resolver, timeout: 0.1)

        expect(input).not_to be_valid
        expect(input.error).to eq(described_class::TIMEOUT_ERROR)
      end
    end

    describe "unexpected exceptions" do
      it "lets non-DNS exceptions propagate (no rescue StandardError)" do
        input = Geolocation::Input.new(kind: :url, host: "example.com")
        resolver = FakeResolver.new(error: ArgumentError)

        expect {
          described_class.call(input, resolver: resolver)
        }.to raise_error(ArgumentError)
      end
    end
  end
end
