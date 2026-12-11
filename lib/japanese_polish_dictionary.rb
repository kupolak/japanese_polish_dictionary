# frozen_string_literal: true

require_relative "japanese_polish_dictionary/version"
require_relative "japanese_polish_dictionary/errors"
require_relative "japanese_polish_dictionary/normalization"
require_relative "japanese_polish_dictionary/query/entry"
require_relative "japanese_polish_dictionary/build/human_csv"
require_relative "japanese_polish_dictionary/storage"
require_relative "japanese_polish_dictionary/build/builder"
require_relative "japanese_polish_dictionary/query/dictionary"
require_relative "japanese_polish_dictionary/build/updater"

module JapanesePolishDictionary
  def self.build(**) = Builder.new(**).call

  def self.update(**) = Updater.call(**)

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
