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

  # The serialization contract of a bare instance. Since lutaml#1589 a
  # defaulted attribute is OMITTED unless a mapping rule says otherwise, and
  # lutaml's two construction paths disagree about it: `Point.new` omits a
  # defaulted coordinate, while `Point.from_json("{}")` materializes one. So
  # the earlier `render_default`-free adaptation (which pinned the
  # materialized zeros lutaml#1402 gave every instance) does not hold from the
  # constructor any more.
  #
  # elkrb declares `render_default` on both rules rather than take either
  # path's answer: a Point is a value object whose absent coordinate IS the
  # default, so both coordinates are always written and
  # `to_format(from_format(to_format(x))) == to_format(x)` holds from either
  # side. The initialize shape that used to force explicit zeros -- and with
  # it the `Point.new(foo: 1).to_json == "{}"` rendering -- is gone; the
  # keyword-only arity is all that is left of it.
  describe "serialization of a bare instance" do
    it "renders explicit zeros when built with no arguments" do
      expect(JSON.parse(described_class.new.to_json))
        .to eq("x" => 0.0, "y" => 0.0)
    end

    it "renders defaulted coordinates when built with only unknown keywords" do
      expect(JSON.parse(described_class.new(foo: 1).to_json))
        .to eq("x" => 0.0, "y" => 0.0)
    end

    # The missing coordinate is defaulted internally and rendered too: an
    # omitted key could not survive a round trip, so the default is written.
    it "renders the coordinate it was given next to the defaulted one" do
      expect(JSON.parse(described_class.new(x: 1.0).to_json))
        .to eq("x" => 1.0, "y" => 0.0)
    end

    # The two construction paths are pinned to one answer on purpose. Without
    # `render_default` the constructor wrote `{}` and the parse lane wrote the
    # defaults, so a written-out Point read back as a different document than
    # the one this instance came from -- the round trip below is the guard.
    it "round-trips its own output through JSON and YAML" do
      point = described_class.new(x: 1.0)

      expect(described_class.from_json(point.to_json).to_json)
        .to eq(point.to_json)
      expect(described_class.from_yaml(point.to_yaml).to_yaml)
        .to eq(point.to_yaml)
      expect(described_class.from_json(described_class.new.to_json).to_json)
        .to eq(described_class.new.to_json)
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
