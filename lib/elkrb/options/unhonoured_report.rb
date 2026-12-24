# frozen_string_literal: true

require_relative "element_options"
require_relative "option_map"
require_relative "registry"
require_relative "spellings"

module Elkrb
  module Options
    # @api private
    #
    # The option keys in a graph's elements, at any level, that the registry
    # does not know or does not fully honour, plus the call's own registered
    # keys that are not fully honoured. An element's sources are those of
    # ElementOptions. A key that is partial across algorithms (see
    # Registry's readers) is judged against the algorithm that lays out the
    # element carrying it, and a call key against every algorithm in play.
    # Built and read by Resolver#report_unhonoured.
    class UnhonouredReport
      NESTED_COLLECTIONS = %i[children edges ports labels].freeze
      CONTROL_CHARACTERS = /[[:cntrl:]]/
      ALGORITHM_ID = "elk.algorithm"
      # Takes an algorithm name as written; answers the name it is
      # registered under, or nil when it is not registered.
      AS_WRITTEN = Ractor.make_shareable(:to_s.to_proc)
      private_constant :NESTED_COLLECTIONS, :CONTROL_CHARACTERS, :ALGORITHM_ID

      # @param graph [Elkrb::Graph::Graph]
      # @param spellings [Spellings]
      # @param call [OptionMap] the options passed to the layout call
      # @param root_algorithm [String, nil] the algorithm laying out the
      #   graph, by registered name
      # @param algorithm_name [#call] resolves a name written in the options
      #   to a registered name; AS_WRITTEN takes every name as registered
      def initialize(graph, spellings = Spellings.new,
                     call = OptionMap.new({}, spellings),
                     root_algorithm: nil, algorithm_name: AS_WRITTEN)
        @spellings = spellings
        @graph = graph
        @root_algorithm = root_algorithm
        @algorithm_name = algorithm_name
        @findings = findings_for(graph, call)
      end

      def empty?
        @findings.empty?
      end

      # @return [String] one message naming every finding
      def strict_message
        described = @findings.map do |id, status|
          "#{printable(id)} " \
            "(#{status ? "#{status}, not honoured" : 'unknown'})"
        end
        "strict mode: unknown or unhonoured layout option(s): " \
          "#{described.join(', ')}"
      end

      # Partly honoured and accepted keys warn; unknown keys log at DEBUG
      # because elkjs ignores them too.
      def log
        @findings.each do |id, status|
          if status.nil?
            Elkrb.logger.debug(
              "elkrb: unknown option #{printable(id)}: stored and echoed",
            )
          else
            Elkrb.logger.warn(warning_for(id, status))
          end
        end
      end

      private

      # { canonical id => status }; status is nil for an unknown key. An
      # unknown key in the call is not reported: the call also carries engine
      # flags such as strict. The call's nested properties
      # map is never read as options, so it is not reported either.
      def findings_for(graph, call)
        occurrences(laid_out_elements(graph), call)
          .each_with_object({}) do |(id, algorithms), findings|
          status = Registry.status(id)
          findings[id] = status if unread?(id, status, algorithms)
        end
      end

      # [[canonical id, algorithm/carrier routes that would read it]], one per
      # place a key is written. A call key reaches every level, so any
      # algorithm in play may read it.
      def occurrences(levels, call)
        in_play = levels.filter_map { |_, algorithm, _| algorithm }.uniq
        written = written_occurrences(levels)
        called = call.own_ids.select { |id| Registry.status(id) }
        call_routes = in_play.map { |algorithm| [algorithm, :call] }
        (written + called.map { |id| [id, call_routes] }).uniq
      end

      def written_occurrences(levels)
        levels.flat_map do |options, _, routes|
          options.ids.map { |id| [id, routes] }
        end
      end

      def unread?(id, status, routes)
        status != :honoured &&
          routes.none? do |algorithm, carrier|
            Registry.read_by?(id, algorithm, carrier: carrier)
          end
      end

      # [[ElementOptions, algorithm, carrier]] for every element reachable
      # from the graph, breadth first. Leaf elements inherit the algorithm of
      # their enclosing layout level. Iterative, so a deeply nested graph
      # cannot overflow the stack here; an element reachable by two paths is
      # visited once for each algorithm that would lay out the level above it.
      def laid_out_elements(graph)
        visits = [[graph, @root_algorithm]]
        seen = {}
        visits.filter_map do |element, enclosing| # visits grows as it is walked
          next if seen.key?(key = [element.object_id, enclosing])

          seen[key] = true
          level_of(element, enclosing).tap do |level|
            nested_elements(element).each { |c| visits << [c, level[1]] }
          end
        end
      end

      def level_of(element, enclosing)
        options = ElementOptions.new(element, @spellings)
        algorithm = layout_algorithm(element, options, enclosing)
        [options, algorithm, routes_for(element, algorithm, enclosing)]
      end

      # The algorithm a compound node is laid out by is its own registered
      # elk.algorithm, else the one laying out the level it sits in, the way
      # HierarchicalProcessor picks it.
      def layout_algorithm(element, options, enclosing)
        return enclosing if element.equal?(@graph)
        return enclosing unless compound?(element)

        own = options.value(ALGORITHM_ID)
        (own && @algorithm_name.call(own)) || enclosing
      end

      def compound?(element)
        element.respond_to?(:children) && !Array(element.children).empty?
      end

      # A compound is both the graph laid out by its own algorithm and a node
      # routed by the enclosing algorithm. Its options can therefore be read
      # in either role.
      def routes_for(element, algorithm, enclosing)
        if compound?(element) && !element.equal?(@graph)
          [[algorithm, :compound], [enclosing, :node]].uniq
        else
          [[algorithm, carrier(element)]]
        end
      end

      def carrier(element)
        return :root if element.equal?(@graph)
        return :compound if compound?(element)
        return :edge if element.respond_to?(:sources)
        return :port if element.respond_to?(:side)
        return :label if element.respond_to?(:text)

        :node
      end

      def nested_elements(element)
        NESTED_COLLECTIONS.flat_map do |collection|
          next [] unless element.respond_to?(collection)

          Array(element.public_send(collection))
        end
      end

      # An unknown key comes from the input file; keep control characters
      # and invalid bytes out of the log and the error message.
      def printable(id)
        id.to_s.scrub.gsub(CONTROL_CHARACTERS) { |char| char.dump[1..-2] }
      end

      def warning_for(id, status)
        if status == :partial
          "elkrb: option #{id} is partially honoured: #{Registry.note(id)}"
        else
          "elkrb: option #{id} is accepted but not honoured in this version"
        end
      end
    end
  end
end
