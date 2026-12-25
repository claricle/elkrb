# frozen_string_literal: true

require "lutaml/model"

module Elkrb
  # Why this module exists, in one measurement. An ELKT label holding a lone
  # UTF-16 surrogate, and a coordinate that a layout pass left NaN, both used
  # to fail `to_json` inside Ruby's own generator (JSON::GeneratorError), so an
  # invalid graph could not be written. lutaml 0.12 carries its own format
  # lanes and raises nothing, so the same document now corrupts in silence:
  #
  #   a String that is not text    the attribute is DROPPED -- from JSON, from
  #                                YAML, and from `to_hash`, so a caller cannot
  #                                even inspect what it is about to lose
  #   Float::NAN / Infinity        JSON writes the STRING "NaN", which reads
  #                                back as 0.0
  #
  # Both are elkrb's guarantees rather than lutaml's, so both are enforced
  # here, before the format lane runs, and raised as elkrb errors a caller can
  # rescue by name. YAML keeps a non-finite number: it spells `.nan`/`.inf`
  # and reading it back returns the same value, so there is nothing to refuse.
  #
  # The guard sees what the model holds, which is every value that arrived by
  # deserialization or by a setter. A `.new`-built model cannot carry a broken
  # String at all: lutaml's constructor casts it away first (a lone surrogate
  # becomes "", bytes tagged ASCII-8BIT above 0x7F are cut at the first one),
  # so there is nothing left here to refuse.
  #
  # Every model in the ELK document includes it, because the model a caller
  # emits is the one whose hook runs: the format lane renders children through
  # the class-level `to`, which never calls a child's own instance hook. The
  # root therefore walks its whole subtree, and a nested model emitted on its
  # own is covered by its own inclusion.
  module SerializationGuard
    # The lanes with no number spelling for a non-finite Float: both write the
    # STRING "NaN", which reads back as 0.0. YAML spells `.nan`/`.inf` and
    # round-trips, so neither of its lanes is listed here.
    NO_NUMBER_SPELLING = %i[json jsonl].freeze
    private_constant :NO_NUMBER_SPELLING

    # elkrb echoes the modeled graph and nothing else. lutaml preserves a
    # document's unmodeled residue as a Complement and merges it back on
    # output (lutaml#1704, 0.12.19+); every lane attaches it through this
    # writer, so the residue is dropped where it arrives.
    def complement=(_complement)
      @complement = nil
    end

    # lutaml's own format-validation hook: `Lutaml::Model::Serialize#to_format`
    # calls it before handing the document to a format lane. Sitting here
    # rather than in a setter is the point -- a value arrives through a
    # constructor, a setter, a layout pass, or deserialization, and it is the
    # document that has to be sound. `super` keeps the hook lutaml declares
    # for the formats it validates itself (XML's root-mapping check).
    def validate_root_mapping!(format, options)
      guard_serializable!(format)
      super
    end

    private

    def guard_serializable!(format)
      each_scalar(self, "") do |value, path|
        guard_text!(value, path) if value.is_a?(String)
        guard_number!(value, path, format) if value.is_a?(Float)
      end
    end

    def guard_text!(value, path)
      return if text?(value)

      raise InvalidTextError.new(path: path, value: value)
    end

    def guard_number!(value, path, format)
      return if value.finite? || !NO_NUMBER_SPELLING.include?(format)

      raise NonFiniteNumberError.new(path: path, value: value,
                                     output_format: format)
    end

    # Whether a String can be carried as text at all: valid in UTF-8, or
    # transcodable to it. A lone surrogate fails the first test and bytes
    # tagged ASCII-8BIT above 0x7F fail the second -- the JSON lane writes
    # those as a truncated string, silently.
    def text?(value)
      return value.valid_encoding? if value.encoding == Encoding::UTF_8

      value.encode(Encoding::UTF_8).valid_encoding?
    rescue Encoding::InvalidByteSequenceError, Encoding::UndefinedConversionError
      false
    end

    # Yields every String and Float reachable from `model`'s declared
    # attributes, with the attribute path it was found at. Declared
    # attributes only: `Port#node` is a plain accessor for layout to walk
    # upwards, and serializing it would be a cycle.
    def each_scalar(model, path, &)
      model.class.attributes(model.lutaml_register).each do |name, attr|
        next if attr.derived?

        leaf_path = [path, name].reject(&:empty?).join(".")
        each_scalar_value(model.public_send(name), leaf_path, &)
      end
    end

    def each_scalar_value(value, path, &)
      case value
      when String, Float
        yield value, path
      when Array
        each_scalar_in_array(value, path, &)
      when Hash
        each_scalar_in_hash(value, path, &)
      when Lutaml::Model::Serializable
        each_scalar(value, path, &)
      end
    end

    def each_scalar_in_array(values, path, &)
      values.each_with_index do |item, index|
        each_scalar_value(item, "#{path}[#{index}]", &)
      end
    end

    # A Hash carries two Strings per entry, and its keys are caller-supplied in
    # `properties` and `layout_options`, so both halves are walked.
    def each_scalar_in_hash(pairs, path, &)
      pairs.each do |key, item|
        each_scalar_value(key, "a key of #{path}", &)
        each_scalar_value(item, "#{path}[#{key.inspect}]", &)
      end
    end
  end
end
