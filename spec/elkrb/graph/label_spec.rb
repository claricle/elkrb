# frozen_string_literal: true

require "spec_helper"

RSpec.describe Elkrb::Graph::Label do
  # `properties` is the one open map every other model already carries; without
  # it an elkjs label silently loses whatever the caller parked there.
  describe "properties" do
    it "round-trips through JSON" do
      source = %({"id":"l","text":"A","properties":{"kind":"title"}})

      expect(JSON.parse(described_class.from_json(source).to_json))
        .to eq(JSON.parse(source))
    end

    it "reads the map from JSON" do
      label = described_class.from_json(
        %({"id":"l","properties":{"kind":"title"}}),
      )

      expect(label.properties).to eq("kind" => "title")
    end

    it "round-trips through YAML" do
      yaml = "id: l\nproperties:\n  kind: title\n"

      expect(YAML.safe_load(described_class.from_yaml(yaml).to_yaml))
        .to eq(YAML.safe_load(yaml))
    end

    it "omits the key when the input carried none" do
      label = described_class.from_json(%({"id":"l","text":"A"}))

      expect(JSON.parse(label.to_json)).not_to have_key("properties")
    end
  end

  # An unsized label is nil-sized, not 0x0. `omit_size_for_unsized_input`
  # fails a label that gained a size, and the layout read sites treat nil as
  # 0, so the two states have to stay distinguishable all the way out to the
  # document. This is why Label defines no constructor: lutaml#1596 runs a
  # class-defined constructor on the parse path, and the `@x ||= 0.0` shape it
  # used to carry turned every committed label without coordinates into
  # `"x":0.0,"y":0.0` in the output.
  describe "geometry it was not given" do
    it "stays nil in the model and absent from the document" do
      label = described_class.from_json(%({"id":"l","text":"A"}))

      expect([label.x, label.y, label.width, label.height]).to all(be_nil)
      expect(JSON.parse(label.to_json)).to eq("id" => "l", "text" => "A")
    end

    it "round-trips a size it was given, including a zero one" do
      label = described_class.from_json(%({"id":"l","width":0.0,"height":14.0}))

      expect(JSON.parse(label.to_json))
        .to eq("id" => "l", "width" => 0.0, "height" => 14.0)
    end
  end
end
