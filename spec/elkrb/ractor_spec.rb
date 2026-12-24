# frozen_string_literal: true

require "spec_helper"

# The Context architecture for Ractor safety (CONTEXT-ARCHITECTURE.md):
# the global read-only content — the algorithm registry and the option
# tables — is shared with every Ractor, so a worker lays out a graph on
# its own.
RSpec.describe "Ractor support", if: defined?(Ractor) do
  def ractor_result(ractor)
    ractor.respond_to?(:value) ? ractor.value : ractor.take
  end

  it "keeps the algorithm registry shareable" do
    algorithms = Elkrb::Layout::AlgorithmRegistry.available_algorithms
    expect(algorithms).to include("layered")
    expect(Ractor).to be_shareable(Elkrb::Layout::Algorithms::Layered::BkNodePlacer::PASSES)
  end

  it "lays out a chain graph in a worker Ractor" do
    graph_json = JSON.generate(
      "id" => "root",
      "children" => [
        { "id" => "n0", "width" => 30, "height" => 20 },
        { "id" => "n1", "width" => 30, "height" => 20 },
      ],
      "edges" => [{ "id" => "e1", "sources" => ["n0"], "targets" => ["n1"] }],
    ).freeze
    main = Elkrb.layout(JSON.parse(graph_json), algorithm: "layered")

    worker = Ractor.new(graph_json) do |json|
      graph = Elkrb.layout(JSON.parse(json), algorithm: "layered")
      graph.children.map { |node| [node.id, node.x, node.y] }
    end
    positions = ractor_result(worker)
    expect(positions).to eq(main.children.map { |node|
      [node.id, node.x, node.y]
    })
    expect(positions.flat_map { |_id, x, y| [x, y] }).to all(satisfy(&:finite?))
  end
end
