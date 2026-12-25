# frozen_string_literal: true

require "spec_helper"
require "json"
require "support/sirena_provenance"

RSpec.describe "sirena consumer capture fixtures" do
  dir = "spec/fixtures/consumers/sirena"
  captured = %w[
    c4_nested class_flat er flowchart_lr flowchart_td sequence
    state user_journey
  ]
  spacings = {
    "elk.spacing.nodeNode" => 75.0,
    "elk.spacing.edgeNode" => 30,
    "elk.spacing.edgeEdge" => 30,
  }
  # Option maps sirena's own build_elk_options produces for algorithms it
  # does not emit yet. They are applied to flowchart_td.json here instead
  # of being committed as four near-identical copies of that file.
  synthetic_options = {
    "mrtree" => { "algorithm" => "mrtree",
                  "elk.direction" => "DOWN" },
    "sporeOverlap" => { "algorithm" => "sporeOverlap",
                        "elk.direction" => "DOWN" },
    "stress" => { "algorithm" => "stress",
                  "elk.direction" => "DOWN" }.merge(spacings),
    "force" => { "algorithm" => "force",
                 "elk.direction" => "DOWN" }.merge(spacings),
  }

  def fixture(dir, name)
    JSON.parse(File.read(File.join(dir, "#{name}.json")))
  end

  def option_maps(node, acc = [])
    acc << [node["id"], node["layoutOptions"]] if
      node.key?("layoutOptions")
    (node["children"] || []).each { |child| option_maps(child, acc) }
    acc
  end

  # Every node in the graph, root included, that carries a boundary_type.
  def boundary_types(node, acc = {})
    type = node.dig("metadata", "boundary_type")
    acc[node["id"]] = type unless type.nil?
    (node["children"] || []).each { |child| boundary_types(child, acc) }
    acc
  end

  # Every `metadata` map in the document, in document order. The whole map is
  # collected rather than the key's presence, so a value that survived only in
  # shape -- an emptied or a stringified map -- fails here too.
  def metadata_values(value, acc = [])
    case value
    when Hash
      acc << value["metadata"] if value.key?("metadata")
      value.each_value { |v| metadata_values(v, acc) }
    when Array then value.each { |v| metadata_values(v, acc) }
    end
    acc
  end

  # known_crash_reason is a shared-example PARAMETER, not a `let` -- a
  # `let(:known_crash_reason) { nil }` defined in this block would shadow
  # an override set by the including `describe`, because `it_behaves_like`
  # nests the shared group's own context closer to the example than the
  # includer, and `let` resolution always prefers the closer definition.
  shared_examples "a graph elkrb echoes back" do |known_crash_reason = nil|
    # Every case sharing these examples, including the synthetic option
    # maps below, runs the algorithm its own layoutOptions names.
    before { pending(known_crash_reason) if known_crash_reason }

    let(:result) do
      Elkrb.layout(JSON.parse(JSON.generate(input), symbolize_names: true))
    end
    let(:output) { JSON.parse(result.to_json) }

    it "runs the algorithm its own layoutOptions names" do
      options = input["layoutOptions"] || {}
      expected = options["elk.algorithm"] || options["algorithm"] || "layered"
      registry = Elkrb::Layout::AlgorithmRegistry
      allow(registry).to receive(:get).and_call_original

      result

      expect(registry).to have_received(:get).with(expected)
    end

    it "echoes every layoutOptions map it was given" do
      given = option_maps(input)

      expect(given).not_to be_empty
      expect(given.map(&:first)).to include(input["id"])
      # Compare the generated JSON, not the parsed values. Ruby's `==`
      # says 75.0 == 75, so an `eq` on the parsed maps cannot see a
      # Float turning into an Integer -- and elk.spacing.nodeNode is a
      # Float 75.0 beside two Integer 30s precisely so this pins the
      # numeric type. Keep the string form; `eq` here is silently weaker.
      expect(JSON.generate(option_maps(output)))
        .to eq(JSON.generate(given))
    end

    # A key elkrb does not model is the caller's, so it is carried rather than
    # destroyed: lutaml's first-class Complement holds the unmodelled residue
    # of a parsed document beside the model and merges it back on
    # serialization (lutaml#1690), and sirena's metadata -- boundary_type and
    # all -- comes back out of a layout round trip. This example pinned the
    # opposite ("drops the unknown metadata key") until lutaml 0.12.44, which
    # is the same drift that carries an unmodelled elkt key through to
    # spec/fixtures/elkt/*.json.
    it "carries the unknown metadata key through to the output" do
      expect(metadata_values(input)).not_to be_empty
      expect(metadata_values(output)).to eq(metadata_values(input))
    end
  end

  it "specs every committed fixture" do
    json = Dir[File.join(dir, "*.json")].map do |f|
      File.basename(f, ".json")
    end
    mmd = Dir[File.join(dir, "src", "*.mmd")].map do |f|
      File.basename(f, ".mmd")
    end

    expect(json.sort).to eq(captured.sort)
    expect(mmd.sort).to eq(captured.sort)
    expect(File).to exist(File.join(dir, "README.md"))
  end

  # Asserts each row is THERE and well-formed, not that it holds one
  # particular value. A copy of the sha here would have to be edited in
  # lockstep with the README on every legitimate re-capture, which is
  # the duplication `rake fixtures:sirena` exists to avoid -- and the
  # DATE said the same thing while being pinned to 2026-08-28 anyway, so
  # re-capturing today failed this example, measured. The format is what
  # the row promises; the value is the README's to own.
  it "records its provenance in the README" do
    readme_path = File.join(dir, "README.md")

    expect(SirenaProvenance.expected_sha(readme_path)).to match(/\A\h{40}\z/)
    expect(File.read(readme_path))
      .to match(/^\|\s*captured on\s*\|\s*\d{4}-\d{2}-\d{2}\s*\|/)
  end

  captured.each do |name|
    describe "#{name}.json" do
      let(:input) { fixture(dir, name) }

      it_behaves_like "a graph elkrb echoes back"
    end
  end

  synthetic_options.each do |algorithm, options|
    describe "flowchart_td.json with the #{algorithm} option map" do
      let(:input) do
        fixture(dir, "flowchart_td").merge("layoutOptions" => options)
      end

      it_behaves_like "a graph elkrb echoes back"
    end
  end

  describe "c4_nested.json structure" do
    let(:graph) { fixture(dir, "c4_nested") }
    let(:acme) { graph["children"].find { |c| c["id"] == "acme" } }
    let(:shop) { acme["children"].find { |c| c["id"] == "shop" } }
    let(:billing) { acme["children"].find { |c| c["id"] == "billing" } }

    it "nests acme under the root and shop and billing under acme" do
      expect(graph["children"].map { |c| c["id"] }).to eq(%w[acme customer])
      expect(acme["children"].map { |c| c["id"] }).to eq(%w[shop billing])
      expect(shop["children"].map { |c| c["id"] }).to eq(%w[webapp api])
      expect(billing["children"].map { |c| c["id"] }).to eq(%w[ledger billdb])
    end

    it "marks only acme, shop and billing as boundaries" do
      expect([acme, shop, billing]
        .map { |n| n["metadata"]["boundary_type"] })
        .to eq(%w[Enterprise_Boundary System_Boundary System_Boundary])
      # Walk the WHOLE graph, root included. Naming only the boundaries
      # and their children left `customer` -- the root's other child --
      # unexamined, so a boundary_type appearing there kept this example
      # green. "only" is a claim about every node, so every node is read.
      expect(boundary_types(graph))
        .to eq("acme" => "Enterprise_Boundary",
               "shop" => "System_Boundary",
               "billing" => "System_Boundary")
    end

    it "carries elk.algorithm box on all three boundaries" do
      expect([acme, shop, billing]
        .map { |n| n["layoutOptions"]["elk.algorithm"] })
        .to all(eq("box"))
    end

    it "routes rel_1 from api in shop to ledger in billing" do
      edges = graph["edges"].to_h do |edge|
        [edge["id"], edge["sources"] + edge["targets"]]
      end

      expect(edges).to eq(
        "rel_0" => %w[customer webapp],
        "rel_1" => %w[api ledger],
        "rel_2" => %w[ledger billdb],
      )
    end

    it "carries a layoutOptions map on the root and every boundary" do
      expect(option_maps(graph).map(&:first)).to eq(%w[c4 acme shop billing])
    end
  end
end
