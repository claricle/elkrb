# frozen_string_literal: true

require "lutaml/model"
require_relative "../serialization_guard"

module Elkrb
  module Graph
    class Label < Lutaml::Model::Serializable
      include SerializationGuard

      attribute :id, :string
      attribute :text, :string
      attribute :x, :float
      attribute :y, :float
      attribute :width, :float
      attribute :height, :float
      attribute :layout_options, :hash
      attribute :properties, :hash

      key_value do
        map "id", to: :id
        map "text", to: :text
        map "x", to: :x
        map "y", to: :y
        map "width", to: :width
        map "height", to: :height
        map "layoutOptions", to: :layout_options
        map "properties", to: :properties
      end

      yaml do
        map "id", to: :id
        map "text", to: :text
        map "x", to: :x
        map "y", to: :y
        map "width", to: :width
        map "height", to: :height
        map "layout_options", to: :layout_options
        map "properties", to: :properties
      end

      # No `initialize` on purpose, and none may coerce a missing coordinate
      # or size to 0.0. An unset label geometry is nil by contract (Decision
      # 5): the layout read sites treat a nil size as 0, and
      # `omit_size_for_unsized_input` fails a label that gained one, so
      # "unsized" has to stay distinguishable from "sized 0x0". It is omitted
      # from every format for the same reason -- a document that carries no
      # width reads back as no width.
      #
      # The coercion used to be harmless, because lutaml's key-value walk
      # built its instances from a bare allocate and this method never ran on
      # the parse path. Since lutaml#1596 the walk constructs a class that
      # defines its own constructor through that constructor, so the zeros
      # reached both the model (`label.width` was 0.0 for an unsized label) and
      # the serialization, and every committed elkt expectation that carries a
      # label without coordinates grew `"x":0.0,"y":0.0`.

      # Normalizes a Symbol key however the options arrive — a constructor,
      # a plain setter, or lutaml's own deserialization, which routes through
      # here too. This is the single normalization point: a :hash-typed
      # attribute otherwise stores a raw, unnormalized Hash.
      def layout_options=(value)
        value_set_for(:layout_options)
        attr = self.class.attributes(lutaml_register)[:layout_options]
        cast = attr.cast_value(DeepStringifyKeys.call(value), lutaml_register)
        instance_variable_set(:@layout_options, NormalizeOptionKeys.call(cast))
      end
    end
  end
end
