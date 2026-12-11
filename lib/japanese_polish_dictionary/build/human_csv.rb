# frozen_string_literal: true

require "csv"
require "date"

module JapanesePolishDictionary
  # Reads the released word2.csv, not the older word01.csv files or editor exports.
  class HumanCSV
    include Enumerable

    VERSION = "1.10"
    LAST_COLUMN = {
      "HEADER" => 2, "BEGIN" => 1, "END" => 1, "KANJI" => 4,
      "READING" => 8, "COMMON" => 2, "INFO_ENG" => 2, "INFO_POL" => 2,
      "SENSE_COMMON" => 8, "SENSE_ENG" => 3, "SENSE_POL" => 3
    }.freeze

    attr_reader :header, :record_number

    def initialize(path)
      @path = path
    end

    def each
      return enum_for(:each) unless block_given?

      @header = @current = nil
      @record_number = 0
      File.open(@path, "r:bom|utf-8") do |input|
        @input = input
        CSV.new(input).each do |raw|
          @record_number += 1
          row = raw.map { |value| value || "" }
          fail_format("Invalid UTF-8 or NUL byte") if row.any? { |cell| !cell.valid_encoding? || cell.include?("\0") }
          next if row.all?(&:empty?)

          entry = read(row)
          yield entry if entry
        end
      end
      fail_format("Missing HEADER") unless header
      fail_format("Missing END for entry #{@current[:id]}") if @current
      self
    rescue CSV::MalformedCSVError, ArgumentError => error
      fail_format(error.message)
    ensure
      @input = nil
    end

    # The share of the file read so far, 0.0..1.0; a little ahead of the entry just yielded, as CSV reads in chunks.
    def fraction = @input ? @input.pos.fdiv(@input.size) : 1.0

    private

    # Applies one record to the entry being read; returns the entry once its END record arrives.
    def read(row)
      type = row[0]
      validate_shape(type, row)
      return read_header(row) if type == "HEADER"

      fail_format("HEADER must precede entries") unless header
      id = positive_integer(row[1])
      return begin_entry(id) if type == "BEGIN"

      fail_format("#{type} outside an entry or mismatched entry ID") unless @current && @current[:id] == id
      case type
      when "END" then return end_entry
      when "KANJI" then @current[:written_forms] << written_form(row)
      when "READING" then @current[:readings] << reading(row)
      when "COMMON" then @current[:loanwords].concat(loanwords(row))
      when "INFO_ENG", "INFO_POL" then read_note(type, row)
      when "SENSE_COMMON" then begin_sense(row)
      when "SENSE_ENG", "SENSE_POL" then read_glosses(type, row)
      end
      nil
    end

    def validate_shape(type, row)
      fail_format("Expected 11 columns, got #{row.length}") unless row.length == 11
      last = LAST_COLUMN[type] or fail_format("Unknown record type #{type.inspect}")
      fail_format("Unexpected nonempty columns for #{type}") unless row[(last + 1)..].all?(&:empty?)
    end

    def read_header(row)
      fail_format("Duplicate or misplaced HEADER") if header || @current
      fail_format("Unsupported source format #{row[1].inspect}; expected #{VERSION}") unless row[1] == VERSION
      Date.iso8601(row[2])
      @header = { version: row[1], date: row[2] }
      nil
    end

    def begin_entry(id)
      fail_format("Nested BEGIN") if @current
      @current = { id: id, written_forms: [], readings: [], senses: [], notes: [], loanwords: [] }
      nil
    end

    def end_entry
      validate_entry(@current)
      entry, @current = @current, nil
      entry
    end

    def written_form(row) = { text: required(row[2]), information: list(row[3]), priorities: list(row[4]) }

    def reading(row)
      fail_format("Unknown no-kanji marker #{row[5].inspect}") unless ["-", "NO_KANJI"].include?(row[5])
      { text: required(row[3]), kana_type: required(row[2]), romaji: optional(row[4]), no_kanji: row[5] == "NO_KANJI",
        written_restrictions: list(row[6]), information: list(row[7]), priorities: list(row[8]) }
    end

    def loanwords(row)
      nested(row[2], [4]).map do |fields|
        { type: optional(fields[0]), wasei: optional(fields[1]), language: optional(fields[2]), text: fields[3] }
      end
    end

    # English notes are validated but not retained.
    def read_note(type, row)
      text, separator, info_type = row[2].rpartition("|")
      fail_format("Invalid entry information") if separator.empty? || text.empty? || info_type.empty?
      @current[:notes] << { text: text, type: info_type } if type == "INFO_POL"
    end

    def begin_sense(row)
      @sense_languages = {}
      @current[:senses] << { number: @current[:senses].length + 1,
        written_restrictions: list(row[2]), reading_restrictions: list(row[3]), parts_of_speech: list(row[4]),
        references: references(row[5]), fields: list(row[6]), information: list(row[7]), dialects: list(row[8]),
        glosses: [], notes: [] }
    end

    # English glosses are validated but not retained.
    def read_glosses(type, row)
      sense = @current[:senses].last or fail_format("Language sense without SENSE_COMMON")
      fail_format("Duplicate #{type} for one sense") if @sense_languages[type]
      @sense_languages[type] = true
      glosses = nested(row[2], [1, 2]).map { |fields| { text: required(fields[0]), type: optional(fields[1]) } }
      return unless type == "SENSE_POL"

      sense[:glosses] = glosses
      sense[:notes] = list(row[3])
    end

    def list(value) = value.to_s.split("\n").map { |item| item.delete_suffix("\r") }.reject(&:empty?)
    def optional(value) = value.nil? || value.empty? || value == "-" ? nil : value
    def required(value) = value.nil? || value.empty? ? fail_format("Required field is empty") : value

    def positive_integer(value)
      fail_format("Invalid positive integer #{value.inspect}") unless value.to_s.match?(/\A[1-9][0-9]*\z/)
      Integer(value)
    end

    def nested(value, widths)
      return [] if value.empty?

      CSV.parse(value, col_sep: "|").map do |row|
        fail_format("Invalid nested CSV width #{row.length}") unless widths.include?(row.length)
        row.map { |cell| cell || "" }
      end
    end

    def references(value)
      nested(value, [1, 7]).map do |fields|
        next({ text: optional(fields[0]) }) if fields.length == 1

        { type: optional(fields[0]), dictionary: optional(fields[1]),
          entry_id: optional(fields[2]) && positive_integer(fields[2]),
          sense_number: optional(fields[3]) && positive_integer(fields[3]),
          written: optional(fields[4]), reading: optional(fields[5]), text: optional(fields[6]) }
      end
    end

    def validate_entry(entry)
      fail_format("Entry has no reading or sense") if entry[:readings].empty? || entry[:senses].empty?
      written = entry[:written_forms].map { |form| form[:text] }
      readings = entry[:readings].map { |form| form[:text] }
      fail_format("Duplicate written form or reading") if written.uniq != written || readings.uniq != readings
      entry[:readings].each do |reading|
        fail_format("Unknown reading restriction") unless (reading[:written_restrictions] - written).empty?
        fail_format("NO_KANJI reading has written restrictions") if reading[:no_kanji] && !reading[:written_restrictions].empty?
      end
      entry[:senses].each do |sense|
        fail_format("Unknown sense restriction") unless (sense[:written_restrictions] - written).empty? && (sense[:reading_restrictions] - readings).empty?
      end
    end

    def fail_format(message)
      raise FormatError, "CSV record #{record_number}: #{message}"
    end
  end
end
