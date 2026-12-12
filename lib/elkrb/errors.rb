# frozen_string_literal: true

module Elkrb
  # Base error class for Elkrb
  class Error < StandardError; end

  # Exception raised when an unsupported configuration is detected
  class UnsupportedConfigurationException < Error
    attr_reader :option, :value

    def initialize(message, option: nil, value: nil)
      @option = option
      @value = value
      super(message)
    end
  end

  # Exception raised when graph validation fails
  class ValidationError < Error; end

  # Exception raised when a model cannot be emitted. Carries the attribute path
  # the offender sits at, so a caller can name it without re-parsing the
  # message. See Elkrb::SerializationGuard for why these are raised at all.
  class SerializationError < Error
    attr_reader :path

    def initialize(message, path: nil)
      @path = path
      super(message)
    end
  end

  # A String attribute that is not text in any encoding: a lone UTF-16
  # surrogate (the ELKT lexer packs it to CESU-8, which is not valid UTF-8), or
  # bytes tagged ASCII-8BIT above 0x7F. Reaching a format lane, such a value is
  # dropped or truncated in silence -- in every format, `to_hash` included.
  class InvalidTextError < SerializationError
    attr_reader :value

    def initialize(path:, value:)
      @value = value
      super("#{path} holds a String no output format can carry " \
            "(#{value.encoding.name}, bytes #{bytes_of(value)}): it would be " \
            "dropped or truncated, not written", path: path)
    end

    private

    def bytes_of(value)
      value.bytes.first(12).map { |byte| format("%02X", byte) }.join(" ")
    end
  end

  # A non-finite number (NaN, Infinity) on its way into a format that has no
  # spelling for it: the JSON lanes write the STRING "NaN", which reads back
  # as 0.0. YAML spells `.nan`/`.inf` and round-trips, so it is not refused.
  class NonFiniteNumberError < SerializationError
    attr_reader :value, :output_format

    def initialize(path:, value:, output_format:)
      @value = value
      @output_format = output_format
      super("#{path} is #{value}, which #{output_format.to_s.upcase} has no " \
            "number spelling for: it would be written as the string " \
            "#{value.inspect}", path: path)
    end
  end

  # Exception raised when input cannot be parsed. Carries the source position
  # so a caller can report it without re-parsing the message.
  class ParseError < Error
    attr_reader :line, :column

    def initialize(message, line: nil, column: nil)
      @line = line
      @column = column
      super(message)
    end
  end

  # Exception raised when an algorithm is not found
  class AlgorithmNotFoundError < Error
    attr_reader :algorithm_name

    def initialize(algorithm_name)
      @algorithm_name = algorithm_name
      super("Unknown layout algorithm: #{algorithm_name}")
    end
  end

  # Raised when a command has already ATTEMPTED to report its own failure and
  # the only thing left to decide is the exit status. Reporting is best-effort:
  # a dead stdout leaves nothing printed and this is still raised, so do not
  # assume the user saw anything. `exe/elkrb` turns it into `exit 1`; a library
  # caller rescues it and keeps its process.
  class CommandFailed < Error; end
end
