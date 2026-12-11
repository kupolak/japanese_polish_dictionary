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

  # Deletes a dictionary database and its lock file, and refuses any file that is not a dictionary.
  # A symbolic link is removed; the database it points to stays.
  def self.remove(database:)
    self.open(database, &:manifest)
    File.open("#{database}.lock", File::RDWR | File::CREAT, 0o600) do |lock|
      lock.flock(File::LOCK_EX) # waits for a build or update in progress
      bytes = File.lstat(database).size
      File.delete(database, lock.path)
      { removed: true, database: File.expand_path(database), bytes: bytes }
    end
  end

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
