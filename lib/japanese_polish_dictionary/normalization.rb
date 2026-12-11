# frozen_string_literal: true

module JapanesePolishDictionary
  module Normalization
    module_function

    def text(value)
      value.to_s.unicode_normalize(:nfc)
    end

    def reading(value)
      text(value).tr("ァ-ヶ", "ぁ-ゖ")
    end

    # Polish letters without their diacritics, so that "jesc" finds "jeść".
    def fold(value)
      value.tr("ąćęłńóśźżĄĆĘŁŃÓŚŹŻ", "acelnoszzACELNOSZZ")
    end

    # ponytail: romaji is matched as upstream spells it (Hepburn, long vowels as "ou" and "uu"), less case and punctuation.
    def romaji(value)
      value.downcase.gsub(/[^a-z0-9]/, "")
    end

    def query(value)
      value = text(value)
      raise ArgumentError, "Query must contain 1–200 characters and no control characters" if value.match?(/[[:cntrl:]]/)

      value = value.strip
      raise ArgumentError, "Query must contain 1–200 characters and no control characters" if value.empty? || value.length > 200

      value
    end

    def limit(value)
      value = Integer(value)
      raise ArgumentError, "Limit must be between 1 and 100" unless (1..100).cover?(value)

      value
    end
  end
end
