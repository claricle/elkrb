# frozen_string_literal: true

require_relative "../options/registry"

module Elkrb
  module Layout
    class AlgorithmRegistry
      # GLOBAL READ-ONLY content (CONTEXT-ARCHITECTURE.md): the tables
      # are published copy-on-write and deep-frozen, so a worker Ractor
      # reads the frozen snapshot (a plain class-level Hash raises
      # Ractor::IsolationError there). Registration happens at load, on
      # the main Ractor.
      @algorithms = {}.freeze
      @metadata = {}.freeze

      class << self
        # Resolves the same way #get does, so re-registering an algorithm
        # under another spelling replaces it instead of standing up a second
        # entry beside it under the folded key.
        def register(name, algorithm_class, metadata = {})
          name_str = resolve_key(name)
          @algorithms = Ractor.make_shareable(
            @algorithms.merge(name_str => algorithm_class),
          )
          @metadata = Ractor.make_shareable(
            @metadata.merge(name_str => metadata),
          )
        end

        def get(name)
          @algorithms[resolve_key(name)]
        end

        # @api private
        # @param name [String] an algorithm name, in any spelling #get takes
        # @return [String, nil] the key the algorithm is registered under, or
        #   nil when none is, as for a name with invalid bytes
        def registered_name(name)
          return unless name.to_s.valid_encoding?

          key = resolve_key(name)
          key if @algorithms.key?(key)
        end

        def available_algorithms
          @algorithms.keys.sort
        end

        def algorithm_info(name)
          name_str = resolve_key(name)
          algorithm_class = @algorithms[name_str]
          return nil unless algorithm_class

          metadata = @metadata[name_str] || {}

          {
            id: name_str,
            name: metadata[:name] || name_str.capitalize,
            description: metadata[:description] || "",
            category: metadata[:category] || "general",
            supports_hierarchy: metadata[:supports_hierarchy] || false,
            supported_options: supported_options_for(name_str, algorithm_class),
          }
        end

        def all_algorithm_info
          available_algorithms.map { |name| algorithm_info(name) }
        end

        private

        # Core (algorithms: :all) registry ids apply generically through
        # BaseAlgorithm's shared mixins (padding, spacing, labels, ports,
        # self-loops). A custom registration using the "compatible
        # interface" escape hatch documented on .register_algorithm (not
        # inheriting BaseAlgorithm) does not get those mixins for free,
        # so it advertises only its own algorithm-specific ids. Checked
        # via `defined?` rather than a require: base_algorithm.rb pulls
        # in the full Graph model chain, which this file must not require
        # just to be usable on its own (this class works standalone) —
        # by the time any real caller invokes #algorithm_info, the gem's
        # normal load order has already defined BaseAlgorithm anyway.
        def supported_options_for(name_str, algorithm_class)
          base = ::Elkrb::Layout::Algorithms::BaseAlgorithm if defined?(::Elkrb::Layout::Algorithms::BaseAlgorithm)
          # #ancestors answers the same question as Class#<= and returns a real
          # boolean. `<=` answers nil for an unrelated class, which the
          # escape-hatch path would then hand down as a flag.
          include_all = !base.nil? && algorithm_class.ancestors.include?(base)
          Options::Registry.for_algorithm(name_str, include_all: include_all)
        end

        # Used by #get and #algorithm_info to find the key actually
        # registered for `name`: try the properly snake_cased form first,
        # then fall back to the plain downcased form for the handful of
        # legacy run-together registrations ("mrtree", "libavoid", ...)
        # that predate word-boundary folding. Falls back to the folded
        # form even when unregistered, so callers always get a single,
        # well-defined key back rather than nil.
        def resolve_key(name)
          folded = normalize_name(name)
          return folded if @algorithms.key?(folded)

          legacy = legacy_normalize_name(name)
          @algorithms.key?(legacy) ? legacy : folded
        end

        def normalize_name(name)
          # "org.eclipse.elk.sporeOverlap" / "sporeOverlap" / "spore_overlap"
          # all fold to the same "spore_overlap" key.
          name = name.to_s
          name = name.split(".").last.to_s if name.include?(".")
          name.gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
        end

        def legacy_normalize_name(name)
          name = name.to_s
          name = name.split(".").last.to_s if name.include?(".")
          name.downcase
        end
      end
    end
  end
end
