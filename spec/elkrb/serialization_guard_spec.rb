# frozen_string_literal: true

require "spec_helper"

# The guard exists because lutaml 0.12 stopped raising where 0.8 raised
# JSON::GeneratorError: a value no format can carry now reaches the document
# and corrupts it in silence. Every example below is one of those corruptions,
# asserted as a refusal instead. See lib/elkrb/serialization_guard.rb.
RSpec.describe Elkrb::SerializationGuard do
  def lone_surrogate
    [0xD83D].pack("U").force_encoding(Encoding::UTF_8)
  end

  # A `.new`-built model cannot hold a broken String -- lutaml's constructor
  # casts it away first -- so these arrive the way a real one does: through
  # deserialization, or through a setter.
  def graph_with_label_text(text)
    node = Elkrb::Graph::Node.new(id: "a", width: 1.0, height: 1.0)
    label = Elkrb::Graph::Label.new(id: "l")
    label.text = text
    node.labels = [label]
    graph = Elkrb::Graph::Graph.new
    graph.children = [node]
    graph.edges = []
    graph
  end

  def graph_with_nan(at:)
    graph = Elkrb::Graph::Graph.new
    graph.children = [Elkrb::Graph::Node.new(id: "a", width: 1.0, height: 1.0)]
    graph.edges = []
    at.call(graph)
    graph
  end

  describe "a String no format can carry" do
    it "refuses to write a lone surrogate into JSON" do
      expect { graph_with_label_text(lone_surrogate).to_json }
        .to raise_error(Elkrb::InvalidTextError)
    end

    # to_hash is how a caller inspects a document before writing it. UnGuarded
    # it drops the value there too, so the inspection cannot find it either.
    it "refuses the same value in YAML and in the Hash, not only in JSON" do
      graph = graph_with_label_text(lone_surrogate)

      expect { graph.to_yaml }.to raise_error(Elkrb::InvalidTextError)
      expect { graph.to_hash }.to raise_error(Elkrb::InvalidTextError)
    end

    it "refuses bytes tagged ASCII-8BIT above 0x7F, which are cut" do
      graph = graph_with_label_text("caf\xC3\xA9".dup.force_encoding(Encoding::BINARY))

      expect { graph.to_json }.to raise_error(Elkrb::InvalidTextError)
    end

    it "carries the attribute path and the value" do
      graph = graph_with_label_text(lone_surrogate)

      expect { graph.to_json }
        .to raise_error(Elkrb::InvalidTextError) { |error|
          expect(error.path).to eq("children[0].labels[0].text")
          expect(error.value).to eq(lone_surrogate)
          expect(error).to be_a(Elkrb::SerializationError)
          expect(error).to be_a(Elkrb::Error)
        }
    end

    it "names a Hash key, which is a String too" do
      graph = Elkrb::Graph::Graph.from_hash(
        { "id" => "root", "properties" => { lone_surrogate => 1 },
          "children" => [], "edges" => [] },
      )

      expect { graph.to_json }
        .to raise_error(Elkrb::InvalidTextError) { |error|
          expect(error.path).to eq("a key of properties")
        }
    end

    # A String in another encoding that IS text survives: the lane transcodes
    # it. Refusing that would reject ordinary input.
    it "lets an ISO-8859-1 label through, because it is text" do
      graph = graph_with_label_text("caf\xE9".dup.force_encoding(Encoding::ISO_8859_1))

      expect(graph.to_json).to include("café")
    end

    it "lets an astral character through, because a surrogate pair is text" do
      graph = graph_with_label_text("😀")

      expect(graph.to_json).to include("😀")
    end
  end

  describe "a non-finite number" do
    it "refuses a NaN coordinate on its way into JSON" do
      graph = graph_with_nan(at: ->(g) { g.children[0].x = Float::NAN })

      expect { graph.to_json }
        .to raise_error(Elkrb::NonFiniteNumberError) { |error|
          expect(error.path).to eq("children[0].x")
          expect(error.value).to be_nan
          expect(error.output_format).to eq(:json)
        }
    end

    it "refuses an Infinity nested inside a section's bend points" do
      graph = graph_with_nan(
        at: lambda do |g|
          edge = Elkrb::Graph::Edge.new(id: "e", sources: ["a"], targets: ["a"])
          edge.sections = [
            Elkrb::Graph::EdgeSection.new(
              id: "s",
              start_point: Elkrb::Geometry::Point.new(x: 0.0, y: 0.0),
              end_point: Elkrb::Geometry::Point.new(x: 0.0, y: 0.0),
              bend_points: [
                Elkrb::Geometry::Point.new(x: Float::INFINITY, y: 0.0),
              ],
            ),
          ]
          g.edges = [edge]
        end,
      )

      expect { graph.to_json }
        .to raise_error(Elkrb::NonFiniteNumberError) { |error|
          expect(error.path).to eq("edges[0].sections[0].bend_points[0].x")
        }
    end

    it "refuses a non-finite number inside a properties Hash" do
      graph = Elkrb::Graph::Graph.from_hash(
        { "id" => "root", "properties" => { "w" => Float::NAN },
          "children" => [], "edges" => [] },
      )

      expect { graph.to_json }
        .to raise_error(Elkrb::NonFiniteNumberError) { |error|
          expect(error.path).to eq('properties["w"]')
        }
    end

    it "refuses it on the JSONL lane too, which writes the same string" do
      graph = graph_with_nan(at: ->(g) { g.children[0].x = Float::NAN })

      expect { graph.to_jsonl }
        .to raise_error(Elkrb::NonFiniteNumberError) { |error|
          expect(error.output_format).to eq(:jsonl)
        }
    end

    # Measured, and the reason the refusal is the JSON family's alone: `.nan`
    # reads back as Float::NAN, so a YAML document loses nothing.
    it "lets YAML carry it, because .nan round-trips" do
      graph = graph_with_nan(at: ->(g) { g.children[0].x = Float::NAN })

      expect(graph.to_yaml).to include("x: .nan")
      expect(Elkrb::Graph::Graph.from_yaml(graph.to_yaml).children[0].x)
        .to be_nan
    end
  end

  describe "which models carry it" do
    # A nested model is walked from the root that emits it, so the inclusion
    # matters for a model emitted on its own. One per class, because the list
    # is the contract: a model added to the ELK document joins it.
    it "is included in every model of the ELK document" do
      models = [
        Elkrb::Graph::Graph, Elkrb::Graph::Node, Elkrb::Graph::Edge,
        Elkrb::Graph::EdgeSection, Elkrb::Graph::Label, Elkrb::Graph::Port,
        Elkrb::Graph::NodeConstraints, Elkrb::Graph::RelativeOffset,
        Elkrb::Geometry::Point
      ]

      expect(models).to all(include(described_class))
    end

    it "guards a model emitted on its own, not only a whole graph" do
      point = Elkrb::Geometry::Point.new(x: Float::NAN, y: 0.0)

      expect { point.to_json }
        .to raise_error(Elkrb::NonFiniteNumberError) { |error|
          expect(error.path).to eq("x")
        }
    end
  end

  describe "what it leaves alone" do
    it "writes an ordinary graph unchanged" do
      graph = Elkrb::Graph::Graph.from_hash(
        { "id" => "root",
          "children" => [{ "id" => "a", "width" => 30, "height" => 30 }] },
      )

      expect(JSON.parse(graph.to_json)).to eq(JSON.parse(graph.to_json))
      expect(graph.to_json).to include('"id":"a"')
    end

    # A laid-out graph is the ordinary case: every coordinate finite, every
    # string text. The guard must not make that path fail.
    it "does not stand between a layout pass and its output" do
      graph = Elkrb::Graph::Graph.from_hash(
        { "id" => "root",
          "children" => [{ "id" => "a", "width" => 30, "height" => 30 }] },
      )

      expect { Elkrb.layout(graph, {}).to_json }.not_to raise_error
    end
  end
end
