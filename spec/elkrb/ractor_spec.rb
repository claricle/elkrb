# frozen_string_literal: true

require "spec_helper"
require "json"

# The Context architecture for Ractor safety (CONTEXT-ARCHITECTURE.md):
# the global read-only content -- the algorithm registry and the option
# tables -- is shared with every Ractor, so a worker lays out a graph on its
# own.
#
# WHERE each half runs is load-bearing, so do not merge the two examples:
#
# * The shareability assertions are in-process predicates
#   (`Ractor.shareable?`, which creates no Ractor). They read the global
#   tables as the rest of the suite has left them by the time this example is
#   reached, which is the whole point: a spec that restores an unshareable
#   table -- algorithm_registry_spec.rb's `dup` restore used to -- fails only
#   here, and only in an order that ran it first.
#
# * The worker that lays out a graph runs in a CHILD Ruby process, through
#   CliRunner#run_ruby. On Ruby 3.3 and 3.4 a Ractor created inside a
#   Coverage-tracked process wrecks the tracking, so `bundle exec rake`
#   reports whatever fraction of lib had been covered when the example
#   happened to run and the coverage floor fails on the ORDER rather than on
#   the code. Measured in CI on this branch, same suite and same commit:
#   46.83% line / 13.98% branch on 3.4 ubuntu and 88.08% / 66.95% on 3.3
#   ubuntu, against 96.52% / 87.17% where the Ractor runs in a child. Ruby
#   4.0 is unaffected (96.52% / 87.17% with this file first or last), which
#   is why the split cannot be verified on a 4.0 checkout alone.
#
# The child prints one JSON document and nothing else; its exit status is the
# proof that the worker Ractor was really created and really returned.
CHILD_LAYOUT = <<~RUBY
  require "elkrb"
  require "json"

  graph = {
    "id" => "root",
    "children" => [
      { "id" => "n0", "width" => 30, "height" => 20 },
      { "id" => "n1", "width" => 30, "height" => 20 },
    ],
    "edges" => [{ "id" => "e1", "sources" => ["n0"], "targets" => ["n1"] }],
  }.freeze
  graph_json = JSON.generate(graph).freeze
  positions = lambda do |laid_out|
    laid_out.children.map { |node| [node.id, node.x, node.y] }
  end

  main = positions.call(Elkrb.layout(JSON.parse(graph_json), algorithm: "layered"))

  worker = Ractor.new(graph_json) do |json|
    laid_out = Elkrb.layout(JSON.parse(json), algorithm: "layered")
    laid_out.children.map { |node| [node.id, node.x, node.y] }
  end
  worker_positions = worker.respond_to?(:value) ? worker.value : worker.take

  puts JSON.generate("main" => main, "worker" => worker_positions)
RUBY

RSpec.describe "Ractor support", if: defined?(Ractor) do
  include CliRunner

  # Both registry tables are read through `instance_variable_get` on purpose:
  # they are the class-level state a worker Ractor reads, there is no public
  # reader that answers the table itself, and `Ractor.shareable?` is the
  # question this example asks of it.
  def registry_table(name)
    Elkrb::Layout::AlgorithmRegistry.instance_variable_get(name)
  end

  it "keeps the global layout content shareable" do
    expect(Elkrb::Layout::AlgorithmRegistry.available_algorithms)
      .to include("layered")
    expect(Ractor).to be_shareable(registry_table(:@algorithms))
    expect(Ractor).to be_shareable(registry_table(:@metadata))
    expect(Ractor).to be_shareable(
      Elkrb::Layout::Algorithms::Layered::BkNodePlacer::PASSES,
    )
  end

  it "lays out a chain graph in a worker Ractor" do
    stdout, stderr, status = run_ruby(CHILD_LAYOUT)

    expect(status.exitstatus).to eq(0), stderr
    main, worker = JSON.parse(stdout).values_at("main", "worker")
    expect(worker).to eq(main)
    expect(worker.flat_map { |_id, x, y| [x, y] }).to all(satisfy(&:finite?))
  end
end
