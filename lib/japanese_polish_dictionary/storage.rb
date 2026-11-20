# frozen_string_literal: true

require "sqlite3"
require "json"

module JapanesePolishDictionary
  module Storage
    APPLICATION_ID = 0x4A504450 # JPDP
    SCHEMA_VERSION = 1
    SCHEMA = <<~SQL.freeze
      PRAGMA application_id = #{APPLICATION_ID};
      PRAGMA user_version = #{SCHEMA_VERSION};
      PRAGMA foreign_keys = ON;
      CREATE TABLE metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL);
      CREATE TABLE entries (id INTEGER PRIMARY KEY, common INTEGER NOT NULL, payload TEXT NOT NULL);
      CREATE TABLE forms (
        entry_id INTEGER NOT NULL REFERENCES entries(id),
        kind TEXT NOT NULL CHECK(kind IN ('written', 'reading')),
        text TEXT NOT NULL, key TEXT NOT NULL
      );
      CREATE VIRTUAL TABLE polish USING fts5(entry_id UNINDEXED, meaning, tokenize='unicode61 remove_diacritics 0');
    SQL

    def self.validate!(database)
      unless database.get_first_value("PRAGMA application_id") == APPLICATION_ID &&
          database.get_first_value("PRAGMA user_version") == SCHEMA_VERSION
        raise DatabaseError, "Not a supported JapanesePolishDictionary database"
      end
    end
  end
end
