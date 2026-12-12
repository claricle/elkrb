# frozen_string_literal: true

require "fileutils"
require "tmpdir"

RSpec.describe "elkrb.gemspec" do
  let(:root) { File.expand_path("..", __dir__) }
  let(:gemspec) { Gem::Specification.load(File.join(root, "elkrb.gemspec")) }
  let(:packaged) do
    %w[
      lib/elkrb/version.rb
      exe/elkrb
      README.adoc
      LICENSE
      CHANGELOG.adoc
    ]
  end

  it "packages only the whitelisted paths, even with docs/ in the checkout" do
    Dir.mktmpdir do |dir|
      FileUtils.cp(File.join(root, "elkrb.gemspec"), dir)
      # An empty version.rb: spec_helper has already loaded Elkrb::VERSION.
      (packaged + ["docs/handoff/notes.md"]).each do |path|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), "")
      end

      files = Gem::Specification.load(File.join(dir, "elkrb.gemspec")).files

      expect(files).to match_array(packaged)
    end
  end

  it "links metadata to the changelog on the release branch" do
    expect(gemspec.metadata.fetch("changelog_uri"))
      .to eq("https://github.com/claricle/elkrb/blob/v2/CHANGELOG.adoc")
  end

  # RubyGems reads a gemspec with the default external encoding, so ONE
  # non-ASCII byte anywhere in the file -- an em dash in a comment is enough --
  # raises Encoding::UndefinedConversionError out of `bundler/setup`, which
  # every `bundle exec` child loads before it runs a line of elkrb. Measured
  # on the lutaml 0.12 migration: `elkrb validate` under
  # RUBYOPT=-EUS-ASCII:US-ASCII died before printing a byte, and the two
  # ASCII-contract examples in spec/elkrb/cli/validate_spec.rb went red.
  it "stays ASCII, so a non-UTF-8 locale can still load it" do
    bytes = File.binread(File.join(root, "elkrb.gemspec"))

    expect(bytes.each_byte.reject { |byte| byte < 0x80 }).to eq([])
  end
end
