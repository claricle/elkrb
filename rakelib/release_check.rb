# frozen_string_literal: true

require "json"
require_relative "../lib/elkrb/version"

# Guards the benchmark evidence that stamps Elkrb::VERSION:
# benchmarks/results/elkrb_summary.json must carry the version in
# lib/elkrb/version.rb.
module ReleaseCheck
  SUMMARY = "benchmarks/results/elkrb_summary.json"

  module_function

  # Returns a list of stale artifacts; empty means current.
  def violations(version: Elkrb::VERSION,
                 summary_path: File.expand_path("../#{SUMMARY}", __dir__))
    recorded = recorded_version(summary_path)
    return [] if recorded == version

    ["#{SUMMARY} records elkrb_version #{recorded || 'missing'}, " \
     "expected #{version}; run bundle exec rake release:prepare"]
  end

  def recorded_version(path)
    return unless File.file?(path)

    JSON.parse(File.read(path))["elkrb_version"]
  rescue JSON::ParserError
    nil
  end
end
