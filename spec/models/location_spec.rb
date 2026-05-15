require "rails_helper"

RSpec.describe Location, type: :model do
  describe "validations" do
    it "saves with all fields populated" do
      location = Location.new(
        ip: "8.8.8.8",
        country_code: "US",
        country_name: "United States",
        region_code: "CA",
        region_name: "California",
        city: "Mountain View",
        zip: "94043",
        latitude: 37.4056,
        longitude: -122.0775,
        time_zone: "America/Los_Angeles",
        continent_code: "NA"
      )
      expect(location.save).to be true
    end

    it "saves with only ip (other fields are nullable)" do
      expect(Location.new(ip: "1.1.1.1").save).to be true
    end

    it "fails validation without ip" do
      location = Location.new(ip: nil)
      expect(location).not_to be_valid
      expect(location.errors[:ip]).to include("can't be blank")
    end

    it "fails AR validation on duplicate ip (sequential)" do
      Location.create!(ip: "8.8.4.4")
      duplicate = Location.new(ip: "8.8.4.4")
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:ip]).to include("has already been taken")
    end

    it "enforces uniqueness at the DB level (skipping AR validations)" do
      Location.create!(ip: "9.9.9.9")
      duplicate = Location.new(ip: "9.9.9.9")
      expect { duplicate.save(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end
  end

  describe "Postgres inet column" do
    it "normalises IPv6 addresses so equivalent forms find the same record" do
      record = Location.create!(ip: "::1")
      expect(Location.find_by(ip: "0:0:0:0:0:0:0:1")).to eq(record)
    end

    it "returns an IPAddr instance for the ip attribute" do
      location = Location.create!(ip: "8.8.8.8")
      expect(location.ip).to be_an(IPAddr)
    end

    it "stores ipv6 addresses in canonical form" do
      location = Location.create!(ip: "0:0:0:0:0:0:0:1")
      expect(location.ip.to_s).to eq("::1")
    end
  end
end
