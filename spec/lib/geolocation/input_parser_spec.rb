require "rails_helper"

RSpec.describe Geolocation::InputParser do
  describe ".call" do
    it "always returns a Geolocation::Input (valid input)" do
      expect(described_class.call("8.8.8.8")).to be_a(Geolocation::Input)
    end

    it "always returns a Geolocation::Input (invalid input)" do
      expect(described_class.call("not a real thing")).to be_a(Geolocation::Input)
    end

    it "always returns a Geolocation::Input (nil)" do
      expect(described_class.call(nil)).to be_a(Geolocation::Input)
    end

    describe "IPv4 happy paths" do
      %w[8.8.8.8 1.1.1.1 192.168.0.1 0.0.0.0 255.255.255.255].each do |ip|
        it "parses #{ip} as ipv4 with ip pre-populated" do
          input = described_class.call(ip)

          expect(input).to be_valid
          expect(input.kind).to eq(:ipv4)
          expect(input.value).to eq(ip)
          expect(input.host).to eq(ip)
          expect(input.ip).to eq(ip)
          expect(input.has_ip?).to be(true)
        end
      end

      it "strips surrounding whitespace" do
        input = described_class.call("  8.8.8.8  ")

        expect(input).to be_valid
        expect(input.ip).to eq("8.8.8.8")
      end
    end

    describe "IPv4 invalid" do
      %w[999.999.999.999 1.2.3 1.2.3.4.5 256.256.256.256].each do |bad|
        it "rejects #{bad}" do
          input = described_class.call(bad)

          expect(input).not_to be_valid
          expect(input.error).to be_a(String).and(satisfy { |e| !e.empty? })
        end
      end
    end

    describe "IPv6 happy paths" do
      [ "::1", "2001:db8::1", "fe80::1", "2001:0db8:85a3:0000:0000:8a2e:0370:7334" ].each do |ip|
        it "parses #{ip} as ipv6 with ip pre-populated" do
          input = described_class.call(ip)

          expect(input).to be_valid
          expect(input.kind).to eq(:ipv6)
          expect(input.ip).not_to be_nil
          expect(input.host).to eq(input.ip)
          expect(input.has_ip?).to be(true)
        end
      end
    end

    describe "IPv6 invalid" do
      it "rejects 2001:db8:::1" do
        input = described_class.call("2001:db8:::1")

        expect(input).not_to be_valid
        expect(input.error).not_to be_nil
      end
    end

    describe "URLs with explicit scheme and hostname host" do
      [
        "https://example.com",
        "http://example.com/path",
        "https://sub.example.co.uk/path?query=1",
        "https://example.com:8080/api"
      ].each do |url|
        it "parses #{url} as a URL with ip nil (resolver will fill it)" do
          input = described_class.call(url)

          expect(input).to be_valid
          expect(input.kind).to eq(:url)
          expect(input.host).not_to be_nil
          expect(input.ip).to be_nil
          expect(input.has_ip?).to be(false)
          expect(input.value).to eq(url)
        end
      end
    end

    describe "URLs whose host is an IP literal" do
      it "parses http://8.8.8.8/path as :url and pre-fills ip from the host" do
        input = described_class.call("http://8.8.8.8/path")

        expect(input).to be_valid
        expect(input.kind).to eq(:url)
        expect(input.host).to eq("8.8.8.8")
        expect(input.ip).to eq("8.8.8.8")
        expect(input.has_ip?).to be(true)
        expect(input.value).to eq("http://8.8.8.8/path")
      end

      it "parses http://[::1]/path as :url and pre-fills ip with the bare IPv6" do
        input = described_class.call("http://[::1]/path")

        expect(input).to be_valid
        expect(input.kind).to eq(:url)
        expect(input.host).to eq("[::1]")
        expect(input.ip).to eq("::1")
        expect(input.has_ip?).to be(true)
      end
    end

    describe "URLs without scheme" do
      [
        "example.com",
        "example.com/path",
        "sub.example.co.uk",
        "sub.example.co.uk/path?query=1",
        "example.com:8080/api"
      ].each do |raw|
        it "parses #{raw} as a URL, normalising to https://" do
          input = described_class.call(raw)

          expect(input).to be_valid
          expect(input.kind).to eq(:url)
          expect(input.ip).to be_nil
          expect(input.has_ip?).to be(false)
          expect(input.value).to start_with("https://")
          expect(input.host).not_to include("/")
        end
      end
    end

    describe "specific named assertions" do
      it "example.com → host example.com, value https://example.com, ip nil" do
        input = described_class.call("example.com")

        expect(input.host).to eq("example.com")
        expect(input.value).to eq("https://example.com")
        expect(input.ip).to be_nil
      end

      it "sub.example.co.uk/path?query=1 → host sub.example.co.uk" do
        input = described_class.call("sub.example.co.uk/path?query=1")

        expect(input.host).to eq("sub.example.co.uk")
      end

      it "http://8.8.8.8/path → kind url, host 8.8.8.8, ip 8.8.8.8 (parser detects IP literal)" do
        input = described_class.call("http://8.8.8.8/path")

        expect(input.kind).to eq(:url)
        expect(input.host).to eq("8.8.8.8")
        expect(input.ip).to eq("8.8.8.8")
      end
    end

    describe "invalid input table" do
      cases = [
        [ "nil", nil ],
        [ "empty string", "" ],
        [ "whitespace only", "   " ],
        [ "plain text with space", "hello world" ],
        [ "localhost", "localhost" ],
        [ "http://localhost-no-tld", "http://localhost-no-tld" ],
        [ "ftp://example.com", "ftp://example.com" ],
        [ "javascript:alert(1)", "javascript:alert(1)" ],
        [ "data: URL", "data:text/html,<h1>hi</h1>" ],
        [ "file:///etc/passwd", "file:///etc/passwd" ],
        [ "non-string integer", 12345 ],
        [ "non-string array", [ "8.8.8.8" ] ],
        [ "256.256.256.256", "256.256.256.256" ],
        [ "1.2.3.4.5", "1.2.3.4.5" ]
      ]

      cases.each do |label, raw|
        it "rejects #{label}" do
          input = described_class.call(raw)

          expect(input).not_to be_valid
          expect(input.error).to be_a(String)
          expect(input.error).not_to be_empty
        end
      end
    end

    describe "length limit" do
      it "rejects input longer than MAX_INPUT_LENGTH" do
        input = described_class.call("a" * 3000)

        expect(input).not_to be_valid
        expect(input.error).to match(/too long/)
      end
    end
  end
end
