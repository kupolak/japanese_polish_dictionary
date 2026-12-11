# frozen_string_literal: true

require "sqlite3"
require "json"

module JapanesePolishDictionary
  module Storage
    APPLICATION_ID = 0x4A504450 # JPDP
    SCHEMA_VERSION = 3 # 2 added polish.folded, 3 the romaji forms
    SCHEMA = <<~SQL.freeze
      PRAGMA application_id = #{APPLICATION_ID};
      PRAGMA user_version = #{SCHEMA_VERSION};
      PRAGMA foreign_keys = ON;
      CREATE TABLE metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL);
      CREATE TABLE entries (id INTEGER PRIMARY KEY, common INTEGER NOT NULL, payload TEXT NOT NULL);
      CREATE TABLE forms (
        entry_id INTEGER NOT NULL REFERENCES entries(id),
        kind TEXT NOT NULL CHECK(kind IN ('written', 'reading', 'romaji')),
        text TEXT NOT NULL, key TEXT NOT NULL
      );
      CREATE VIRTUAL TABLE polish USING fts5(entry_id UNINDEXED, meaning, folded, tokenize='unicode61 remove_diacritics 0');
    SQL

    # `outdated: true` also accepts a dictionary built with an older schema, which a rebuild may replace.
    def self.validate!(database, outdated: false)
      version = database.get_first_value("PRAGMA user_version")
      unless database.get_first_value("PRAGMA application_id") == APPLICATION_ID && version.between?(1, SCHEMA_VERSION)
        raise DatabaseError, "Not a supported JapanesePolishDictionary database"
      end
      raise DatabaseError, "Dictionary was built by an older version; rebuild it with jpdict update" unless outdated || version == SCHEMA_VERSION
    end
  end
end
