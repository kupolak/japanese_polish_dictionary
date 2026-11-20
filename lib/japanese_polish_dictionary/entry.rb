# frozen_string_literal: true

module JapanesePolishDictionary
  module Immutable
    def self.freeze(value)
      case value
      when Hash then value.each { |key, item| freeze(key); freeze(item) }
      when Array then value.each { |item| freeze(item) }
      end
      value.freeze
    end
  end

  class Entry
    attr_reader :data

    def initialize(data)
      @data = Immutable.freeze(data)
      freeze
    end

    def id = data.fetch(:id)
    def written_forms = data.fetch(:written_forms)
    def readings = data.fetch(:readings)
    def senses = data.fetch(:senses)
    def notes = data.fetch(:notes)
    def loanwords = data.fetch(:loanwords)
    def to_h = data

    # A pair is valid only if both the reading and the sense permit it.
    def pairs(query: nil, reading: nil, prefix: false)
      query_text = Normalization.text(query) if query
      query_reading = Normalization.reading(query) if query
      reading_key = Normalization.reading(reading) if reading
      readings.flat_map do |pronunciation|
        next [] if reading_key && Normalization.reading(pronunciation[:text]) != reading_key

        forms = if pronunciation[:no_kanji] || written_forms.empty?
          [nil]
        else
          written_forms.map { |form| form[:text] }.select do |form|
            pronunciation[:written_restrictions].empty? || pronunciation[:written_restrictions].include?(form)
          end
        end
        forms.filter_map do |form|
          if query
            keys = [[form && Normalization.text(form), query_text], [Normalization.reading(pronunciation[:text]), query_reading]]
            next unless keys.any? { |candidate, key| candidate && (prefix ? candidate.start_with?(key) : candidate == key) }
          end
          applicable = senses.select do |sense|
            !sense[:glosses].empty? &&
              (sense[:written_restrictions].empty? || sense[:written_restrictions].include?(form)) &&
              (sense[:reading_restrictions].empty? || sense[:reading_restrictions].include?(pronunciation[:text]))
          end
          next if applicable.empty?

          { written: form, reading: pronunciation[:text], sense_numbers: applicable.map { |sense| sense[:number] } }
        end
      end
    end
  end

  class Match
    attr_reader :entry, :query, :match_type, :pairs

    def initialize(entry:, query:, match_type:, pairs:)
      @entry, @query, @match_type = entry, query.freeze, match_type.freeze
      @pairs = Immutable.freeze(pairs)
      freeze
    end

    def id = entry.id

    def senses
      numbers = pairs.flat_map { |pair| pair[:sense_numbers] }.uniq
      entry.senses.select { |sense| numbers.include?(sense[:number]) }
    end

    def meanings = senses.flat_map { |sense| sense[:glosses].map { |gloss| gloss[:text] } }.uniq

    def to_h
      { id: id, query: query, match_type: match_type, pairs: pairs, senses: senses,
        notes: entry.notes, loanwords: entry.loanwords }
    end
  end
end
