# frozen_string_literal: true

require_relative "lib/elkrb/version"

Gem::Specification.new do |spec|
  spec.name = "elkrb"
  spec.version = Elkrb::VERSION
  spec.authors = ["Ribose Inc."]
  spec.email = ["open.source@ribose.com"]

  spec.summary = "ElkRb: Ruby implementation of Eclipse Layout Kernel (ELK)"
  spec.description = <<~HEREDOC
    Pure Ruby implementation of the Eclipse Layout Kernel (ELK) providing automatic
    layout of node-link diagrams. Supports 15 registered layout algorithms.
  HEREDOC

  spec.homepage = "https://github.com/claricle/elkrb"
  spec.license = "BSD-2-Clause"
  # Do not lower this below 3.3. The shared CI matrix starts at 3.3, so a lower
  # floor is a promise nothing tests. Below 3.2 the model gem cannot load at
  # all (it is a syntax error on 3.1 and older, and its own gemspec
  # understates that as ">= 3.0.0").
  spec.required_ruby_version = ">= 3.3.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/claricle/elkrb"
  spec.metadata["changelog_uri"] = "https://github.com/claricle/elkrb/blob/v2/CHANGELOG.adoc"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir.chdir(__dir__) do
    Dir.glob(%w[lib/**/*.rb exe/* README.adoc LICENSE CHANGELOG.adoc]).select { |f| File.file?(f) }
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  # lutaml is the renamed lutaml-model (lutaml/lutaml v0.12.x continues the
  # 0.8.219 line; the owner-directed migration lifted the < 0.9 cap).
  # NodeConstraints mirrors lutaml's own deserialization for the legacy YAML
  # spellings, so a minor bump can change what it does; the suite's
  # legacy-spelling examples are the check.
  #
  # ASCII only, comments included. RubyGems loads a gemspec with the default
  # external encoding, so one non-ASCII byte here is an
  # Encoding::UndefinedConversionError out of `bundler/setup` -- which is how
  # the CLI died under a US-ASCII locale, where `elkrb validate` promises an
  # ASCII report. spec/gemspec_spec.rb holds the line.
  spec.add_dependency "lutaml", "~> 0.12.48"
  spec.add_dependency "thor", "~> 1.4"
end
