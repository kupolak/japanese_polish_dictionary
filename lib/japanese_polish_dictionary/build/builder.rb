# frozen_string_literal: true

require "digest"
require "fileutils"
require "tempfile"
require "time"

module JapanesePolishDictionary
  class Builder
    REPOSITORY = "https://github.com/dedyk/JaponskiSlownik"
    LICENSE_URL = "https://creativecommons.org/licenses/by-nc-sa/4.0/"
    COUNTS = %i[source_entries entries skipped_entries senses polish_senses glosses forms].freeze
    INSERTS = {
      entry: "INSERT INTO entries VALUES (?, ?, ?)",
      form: "INSERT INTO forms VALUES (?, ?, ?, ?)",
      polish: "INSERT INTO polish(entry_id, meaning, folded) VALUES (?, ?, ?)"
    }.freeze
    INDEXES = "CREATE INDEX forms_lookup ON forms(kind, key, entry_id); CREATE INDEX forms_entry ON forms(entry_id); ANALYZE;"

    def initialize(source:, database:, source_revision:, source_release: nil, license_path: nil, expected_sha256: nil, replace: false, progress: nil)
      @source = File.expand_path(source)
      @destination = File.expand_path(database)
      @revision = source_revision.to_s
      @release = source_release
      @license_path = File.expand_path(license_path || File.join(File.dirname(@source), "..", "LICENCE_japanese_polish_dictionary"))
      @expected_sha256, @replace, @progress = expected_sha256, replace, progress
    end

    def call
      validate_inputs!
      FileUtils.mkdir_p(File.dirname(@destination))
      File.open("#{@destination}.lock", File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        validate_destination!
        build
      end
    rescue SQLite3::Exception => error
      raise BuildError, "SQLite build failed: #{error.message}"
    end

    private

    def validate_inputs!
      raise ArgumentError, "Source revision must be a full 40-character Git commit SHA" unless @revision.match?(/\A[0-9a-f]{40}\z/)
      raise BuildError, "Source CSV does not exist" unless File.file?(@source)
      raise BuildError, "Source and destination must be different files" if @source == @destination || (File.exist?(@destination) && File.identical?(@source,
        @destination))
      raise BuildError, "Upstream dictionary license file is required" unless File.file?(@license_path)

      @license_text = File.read(@license_path, encoding: "UTF-8")
      unless @license_text.valid_encoding? && @license_text.include?("Fryderyk Mazurek") &&
          @license_text.include?("Attribution-NonCommercial-ShareAlike 4.0")
        raise BuildError, "Unrecognized upstream dictionary license notice"
      end

      @source_sha256 = Digest::SHA256.file(@source).hexdigest
      return unless @expected_sha256 && @expected_sha256 != @source_sha256

      raise BuildError, "Source SHA-256 does not match the expected checksum"
    end

    def validate_destination!
      raise BuildError, "Destination must not be a symbolic link" if File.symlink?(@destination)
      return unless File.exist?(@destination)
      raise BuildError, "Destination exists; pass replace: true or --replace to rebuild it" unless @replace

      SQLite3::Database.new(@destination, readonly: true) do |database|
        Storage.validate!(database, outdated: true)
      end
    end

    def build
      temporary = Tempfile.create([".jpdict-", ".sqlite3"], File.dirname(@destination))
      temporary.close
      manifest = write_database(temporary.path)
      File.open(temporary.path, "r", &:fsync)
      publish(temporary.path)
      manifest
    ensure
      FileUtils.rm_f([temporary.path, "#{temporary.path}-journal"]) if temporary
    end

    def write_database(path)
      database = SQLite3::Database.new(path)
      database.execute_batch(Storage::SCHEMA)
      parser = HumanCSV.new(@source)
      manifest = nil
      database.transaction do
        counts = import(database, parser)
        raise BuildError, "Source contains no entries with Polish meanings" if counts[:entries].zero?
        raise BuildError, "Source changed during the build" unless Digest::SHA256.file(@source).hexdigest == @source_sha256

        manifest = manifest(parser.header, counts)
        database.execute("INSERT INTO metadata VALUES ('manifest', ?)", [JSON.generate(manifest)])
      end
      database.execute_batch(INDEXES)
      unless database.get_first_value("PRAGMA integrity_check") == "ok" && database.execute("PRAGMA foreign_key_check").empty?
        raise BuildError, "Built database failed integrity checks"
      end

      manifest
    ensure
      database&.close
    end

    # Inserts every entry that has Polish glosses and returns the counts recorded in the manifest.
    def import(database, parser)
      counts = COUNTS.to_h { |name| [name, 0] }
      statements = INSERTS.transform_values { |sql| database.prepare(sql) }
      parser.each do |entry|
        counts[:source_entries] += 1
        polish = entry[:senses].reject { |sense| sense[:glosses].empty? }
        if polish.empty?
          counts[:skipped_entries] += 1
          next
        end
        insert(statements, entry, polish)
        counts[:entries] += 1
        counts[:senses] += entry[:senses].length
        counts[:polish_senses] += polish.length
        counts[:glosses] += polish.sum { |sense| sense[:glosses].length }
        counts[:forms] += entry[:written_forms].length + entry[:readings].length + entry[:readings].count { |form| form[:romaji] }
        @progress&.call(counts.merge(fraction: parser.fraction)) if (counts[:entries] % 5_000).zero?
      end
      counts
    ensure
      statements&.each_value(&:close)
    end

    def insert(statements, entry, polish)
      common = (entry[:written_forms] + entry[:readings]).any? { |form| !form[:priorities].empty? }
      statements[:entry].execute(entry[:id], common ? 1 : 0, JSON.generate(entry))
      entry[:written_forms].each do |form|
        statements[:form].execute(entry[:id], "written", form[:text], Normalization.text(form[:text]))
      end
      entry[:readings].each do |form|
        statements[:form].execute(entry[:id], "reading", form[:text], Normalization.reading(form[:text]))
        statements[:form].execute(entry[:id], "romaji", form[:romaji], Normalization.romaji(form[:romaji])) if form[:romaji]
      end
      meaning = polish.flat_map { |sense| sense[:glosses].map { |gloss| gloss[:text] } }.join("\n")
      statements[:polish].execute(entry[:id], meaning, Normalization.fold(meaning))
    end

    def manifest(header, counts)
      {
        schema_version: Storage::SCHEMA_VERSION, gem_version: VERSION, built_at: Time.now.utc.iso8601,
        source: { repository: REPOSITORY, release: @release, revision: @revision, file: "input/word2.csv", sha256: @source_sha256,
          format: "JaponskiSlownik human CSV", format_version: header[:version], date: header[:date],
          url: "#{REPOSITORY}/blob/#{@revision}/input/word2.csv" }.compact,
        license: { identifier: "CC-BY-NC-SA-4.0", url: LICENSE_URL, attribution: "Słownik japońsko-polski © Fryderyk Mazurek",
          text: @license_text, sha256: Digest::SHA256.hexdigest(@license_text),
          attribution_urls: ["https://www.japonski-pomocnik.pl/info", "https://www.edrdg.org/edrdg/licence.html"],
          notice: "Derived from JaponskiSlownik; reorganized into an SQLite index. See upstream for underlying EDRDG data attribution." },
        counts: counts
      }
    end

    def publish(path)
      if @replace
        File.rename(path, @destination)
      else
        File.link(path, @destination) # Atomic publication without overwriting another file.
        File.unlink(path)
      end
    end
  end
end
