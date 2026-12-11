# frozen_string_literal: true

module JapanesePolishDictionary
  module Immutable
    def self.freeze(value)
      case value
      when Hash then value.each do |key, item|
        freeze(key)
        freeze(item)
      end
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
      reading_key = Normalization.reading(reading) if reading
      query_keys = [Normalization.text(query), Normalization.reading(query)] if query
      candidates = readings.flat_map do |pronunciation|
        next [] if reading_key && Normalization.reading(pronunciation[:text]) != reading_key

        written_for(pronunciation).map { |written| [written, pronunciation[:text]] }
      end
      candidates.filter_map do |written, text|
        next if query_keys && !matches?(query_keys, written, text, prefix)

        numbers = sense_numbers(written, text)
        { written: written, reading: text, sense_numbers: numbers } unless numbers.empty?
      end
    end

    private

    # Written forms a reading may pair with; [nil] when it stands alone.
    def written_for(pronunciation)
      return [nil] if pronunciation[:no_kanji] || written_forms.empty?

      written_forms.map { |form| form[:text] }.select { |written| permitted?(pronunciation[:written_restrictions], written) }
    end

    def matches?(query_keys, written, reading, prefix)
      [written && Normalization.text(written), Normalization.reading(reading)].zip(query_keys).any? do |candidate, key|
        candidate && (prefix ? candidate.start_with?(key) : candidate == key)
      end
    end

    def sense_numbers(written, reading)
      senses.filter_map do |sense|
        next if sense[:glosses].empty?

        sense[:number] if permitted?(sense[:written_restrictions], written) && permitted?(sense[:reading_restrictions], reading)
      end
    end

    def permitted?(restrictions, value) = restrictions.empty? || restrictions.include?(value)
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
