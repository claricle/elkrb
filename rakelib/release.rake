# frozen_string_literal: true

require_relative "release_check"

namespace :release do
  desc "Re-measure the benchmark evidence against the committed fixtures"
  task :prepare do
    ruby "benchmarks/elkrb_benchmark.rb"
  end

  desc "Fail when benchmarks/results/elkrb_summary.json lags version.rb"
  task :check do
    violations = ReleaseCheck.violations
    abort violations.join("\n") unless violations.empty?

    puts "release:check: benchmark evidence matches Elkrb::VERSION " \
         "#{Elkrb::VERSION}"
  end
end
