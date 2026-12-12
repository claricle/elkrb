# frozen_string_literal: true

require "spec_helper"
require "elkrb/geometry/point"

RSpec.describe Elkrb::Geometry::Point do
  describe "construction" do
    it "defaults both coordinates to zero" do
      point = described_class.new

      expect(point.x).to eq(0.0)
      expect(point.y).to eq(0.0)
    end

    it "accepts keyword coordinates" do
      point = described_class.new(x: 3.0, y: 4.0)

      expect(point.x).to eq(3.0)
      expect(point.y).to eq(4.0)
    end

    it "rejects positional coordinates" do
      expect { described_class.new(1.0, 2.0) }.to raise_error(ArgumentError)
    end
  end

  # The serialization contract of a bare instance, which is lutaml's rather
  # than elkrb's since 0.12: constructor defaults are materialized
  # (lutaml/lutaml#1402), so a `.new`-built Point emits both coordinates and
  # `to_format(from_format(to_format(x))) == to_format(x)` holds for it. The
  # initialize shape that used to force explicit zeros -- and with it the
  # `Point.new(foo: 1).to_json == "{}"` rendering -- is gone; the keyword-only
  # arity is all that is left of it.
  describe "serialization of a bare instance" do
    it "renders explicit zeros when built with no arguments" do
      expect(JSON.parse(described_class.new.to_json))
        .to eq("x" => 0.0, "y" => 0.0)
    end

    it "renders defaulted coordinates when built with only unknown keywords" do
      expect(JSON.parse(described_class.new(foo: 1).to_json))
        .to eq("x" => 0.0, "y" => 0.0)
    end

    # The missing coordinate is defaulted internally and rendered too now: an
    # omitted key could not survive a round trip, so the default is written.
    it "renders the coordinate it was given next to the defaulted one" do
      expect(JSON.parse(described_class.new(x: 1.0).to_json))
        .to eq("x" => 1.0, "y" => 0.0)
    end

    # The y key is quoted in YAML on purpose: `y` is a YAML 1.1 boolean-like
    # token, and the emitter quotes it so it cannot read back as true.
    it "renders the same coordinates in YAML, with the y key quoted" do
      expect(described_class.new.to_yaml).to eq("---\nx: 0.0\n\"y\": 0.0\n")
    end
  end

  describe "arithmetic" do
    let(:a) { described_class.new(x: 1.0, y: 2.0) }
    let(:b) { described_class.new(x: 4.0, y: 6.0) }

    it "adds coordinatewise" do
      expect(a + b).to eq(described_class.new(x: 5.0, y: 8.0))
    end

    it "subtracts coordinatewise" do
      expect(b - a).to eq(described_class.new(x: 3.0, y: 4.0))
    end

    it "scales by a factor" do
      expect(a * 3).to eq(described_class.new(x: 3.0, y: 6.0))
    end

    it "divides by a factor" do
      expect(b / 2).to eq(described_class.new(x: 2.0, y: 3.0))
    end

    it "measures distance to another point" do
      expect(a.distance_to(b)).to eql(5.0)
    end
  end

  describe "#==" do
    it "is true for equal coordinates" do
      expect(described_class.new(x: 1.0, y: 2.0))
        .to eq(described_class.new(x: 1.0, y: 2.0))
    end

    it "is false for a non-point" do
      expect(described_class.new(x: 1.0, y: 2.0)).not_to eq("1,2")
    end
  end

  describe "#to_h" do
    it "returns symbol-keyed coordinates" do
      expect(described_class.new(x: 1.0, y: 2.0).to_h).to eql(x: 1.0, y: 2.0)
    end
  end
end
