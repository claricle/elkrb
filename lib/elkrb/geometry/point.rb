# frozen_string_literal: true

require "lutaml/model"
require_relative "../serialization_guard"

module Elkrb
  module Geometry
    class Point < Lutaml::Model::Serializable
      include SerializationGuard

      attribute :x, :float, default: -> { 0.0 }
      attribute :y, :float, default: -> { 0.0 }

      # render_default: both coordinates are always written. A Point is a
      # value object -- an absent coordinate IS the default, so a document
      # that omits it reads back identical -- but lutaml renders the two
      # construction paths differently since #1589: a `.new`-built instance
      # omits a defaulted attribute, while a parsed one (`from_json("{}")`)
      # materializes it. Without this declaration `Point.new.to_json` is `{}`
      # and reading that back and writing it again gives
      # `{"x":0.0,"y":0.0}`, so no Point document round-tripped.
      key_value do
        map "x", to: :x, render_default: true
        map "y", to: :y, render_default: true
      end

      yaml do
        map "x", to: :x, render_default: true
        map "y", to: :y, render_default: true
      end

      # Keyword-only on purpose. lutaml's own constructor takes the attributes
      # Hash as a positional argument, so without this a bare `Point.new(1, 2)`
      # dies inside it with a NoMethodError (`undefined method 'dig' for an
      # instance of Float`) instead of the ArgumentError this gem promises.
      #
      # Nothing else happens here, and nothing may: the explicit zeros it once
      # forced were compensation for lutaml 0.8 not rendering a default nobody
      # had assigned, and the default is rendered by `render_default` now, on
      # the mapping rule, where the wire contract belongs.
      #
      # The keyword-only signature is the API promise: `Point.new(1, 2)`
      # must raise ArgumentError, not the lutaml constructor's NoMethodError.
      # Style/UselessMethodDefinition sees only the bare `super` body.
      def initialize(**attributes) # rubocop:disable Style/UselessMethodDefinition
        super
      end

      def +(other)
        Point.new(x: @x + other.x, y: @y + other.y)
      end

      def -(other)
        Point.new(x: @x - other.x, y: @y - other.y)
      end

      def *(other)
        Point.new(x: @x * other, y: @y * other)
      end

      def /(other)
        Point.new(x: @x / other, y: @y / other)
      end

      def distance_to(other)
        Math.sqrt(((@x - other.x)**2) + ((@y - other.y)**2))
      end

      def ==(other)
        return false unless other.is_a?(Point)

        @x == other.x && @y == other.y
      end

      def to_h
        { x: @x, y: @y }
      end

      def to_s
        "(#{@x}, #{@y})"
      end
    end
  end
end
