# frozen_string_literal: true

require "spec_helper"
require "json"
require "tmpdir"
require_relative "../../rakelib/release_check"

RSpec.describe ReleaseCheck do
  let(:tmpdir) { Dir.mktmpdir }
  let(:summary) { File.join(tmpdir, "elkrb_summary.json") }

  after { FileUtils.remove_entry(tmpdir) }

  def write_summary(version)
    File.write(summary, JSON.generate("elkrb_version" => version))
  end

  it "accepts evidence stamped with the current version" do
    write_summary(Elkrb::VERSION)

    expect(described_class.violations(summary_path: summary)).to eq([])
  end

  it "reports evidence stamped with an older version" do
    write_summary("0.0.1")

    violations = described_class.violations(summary_path: summary)

    expect(violations.size).to eq(1)
    expect(violations.first).to include("0.0.1", Elkrb::VERSION,
                                        "release:prepare")
  end

  it "reports a missing summary" do
    expect(described_class.violations(summary_path: summary))
      .to include(a_string_matching(/missing/))
  end

  it "reports an unreadable summary" do
    File.write(summary, "{")

    expect(described_class.violations(summary_path: summary))
      .to include(a_string_matching(/missing/))
  end
end
