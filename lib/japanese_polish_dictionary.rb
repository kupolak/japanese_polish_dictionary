# frozen_string_literal: true

require_relative "japanese_polish_dictionary/version"
require_relative "japanese_polish_dictionary/errors"
require_relative "japanese_polish_dictionary/normalization"
require_relative "japanese_polish_dictionary/entry"
require_relative "japanese_polish_dictionary/human_csv"
require_relative "japanese_polish_dictionary/storage"
require_relative "japanese_polish_dictionary/builder"
require_relative "japanese_polish_dictionary/dictionary"

module JapanesePolishDictionary
  def self.build(**options) = Builder.new(**options).call

  def self.open(path)
    dictionary = Dictionary.new(path)
    return dictionary unless block_given?

    begin
      yield dictionary
    ensure
      dictionary.close
    end
  end
end
