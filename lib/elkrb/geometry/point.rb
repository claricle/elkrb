# frozen_string_literal: true

require "lutaml/model"
require_relative "../serialization_guard"

module Elkrb
  module Geometry
    class Point < Lutaml::Model::Serializable
      include SerializationGuard

      attribute :x, :float, default: -> { 0.0 }
      attribute :y, :float, default: -> { 0.0 }

      # render_default: a coordinate the constructor defaulted is
      # written out too — an omitted key could not survive a round trip
      # (lutaml omits constructor defaults unless asked: lutaml#1589).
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
      # Nothing else happens here any more. The explicit zeros it used to force
      # were compensation for lutaml 0.8 not rendering a default it had not
      # seen assigned: 0.12 materializes constructor defaults (lutaml#1402), so
      # a `.new`-built Point emits both coordinates whether they were given or
      # defaulted, and `to_format(from_format(to_format(x))) == to_format(x)`
      # holds for it.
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
