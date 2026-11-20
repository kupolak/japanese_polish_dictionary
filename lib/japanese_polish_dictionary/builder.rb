# frozen_string_literal: true

require "digest"
require "fileutils"
require "tempfile"
require "time"

module JapanesePolishDictionary
  class Builder
    REPOSITORY = "https://github.com/dedyk/JaponskiSlownik"
    LICENSE_URL = "https://creativecommons.org/licenses/by-nc-sa/4.0/"

    def initialize(source:, database:, source_revision:, license_path: nil, expected_sha256: nil, replace: false, progress: nil)
      @source = File.expand_path(source)
      @destination = File.expand_path(database)
      @revision = source_revision.to_s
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
      raise BuildError, "Source and destination must be different files" if @source == @destination || (File.exist?(@destination) && File.identical?(@source, @destination))
      raise BuildError, "Upstream dictionary license file is required" unless File.file?(@license_path)
      @license_text = File.read(@license_path, encoding: "UTF-8")
      unless @license_text.valid_encoding? && @license_text.include?("Fryderyk Mazurek") &&
          @license_text.include?("Attribution-NonCommercial-ShareAlike 4.0")
        raise BuildError, "Unrecognized upstream dictionary license notice"
      end
      @source_sha256 = Digest::SHA256.file(@source).hexdigest
      if @expected_sha256 && @expected_sha256 != @source_sha256
        raise BuildError, "Source SHA-256 does not match the expected checksum"
      end
    end

    def validate_destination!
      raise BuildError, "Destination must not be a symbolic link" if File.symlink?(@destination)
      return unless File.exist?(@destination)
      raise BuildError, "Destination exists; pass replace: true or --replace to rebuild it" unless @replace

      SQLite3::Database.new(@destination, readonly: true) do |database|
        Storage.validate!(database)
      end
    end

    def build
      temporary = Tempfile.create([".jpdict-", ".sqlite3"], File.dirname(@destination))
      temporary.close
      database = SQLite3::Database.new(temporary.path)
      database.execute_batch(Storage::SCHEMA)
      parser = HumanCSV.new(@source)
      counts = { source_entries: 0, entries: 0, skipped_entries: 0, senses: 0, polish_senses: 0, glosses: 0, forms: 0 }
      statements = [database.prepare("INSERT INTO entries VALUES (?, ?, ?)"),
        database.prepare("INSERT INTO forms VALUES (?, ?, ?, ?)"),
        database.prepare("INSERT INTO polish(entry_id, meaning) VALUES (?, ?)")]
      database.transaction do
        parser.each do |entry|
          counts[:source_entries] += 1
          polish = entry[:senses].reject { |sense| sense[:glosses].empty? }
          if polish.empty?
            counts[:skipped_entries] += 1
            next
          end
          counts[:entries] += 1
          counts[:senses] += entry[:senses].length
          counts[:polish_senses] += polish.length
          counts[:glosses] += polish.sum { |sense| sense[:glosses].length }
          common = (entry[:written_forms] + entry[:readings]).any? { |form| !form[:priorities].empty? }
          statements[0].execute(entry[:id], common ? 1 : 0, JSON.generate(entry))
          { written: entry[:written_forms], reading: entry[:readings] }.each do |kind, forms|
            forms.each do |form|
              key = kind == :reading ? Normalization.reading(form[:text]) : Normalization.text(form[:text])
              statements[1].execute(entry[:id], kind.to_s, form[:text], key)
              counts[:forms] += 1
            end
          end
          statements[2].execute(entry[:id], polish.flat_map { |sense| sense[:glosses].map { |gloss| gloss[:text] } }.join("\n"))
          @progress&.call(counts.dup) if (counts[:entries] % 5_000).zero?
        end
        raise BuildError, "Source contains no entries with Polish meanings" if counts[:entries].zero?
        raise BuildError, "Source changed during the build" unless Digest::SHA256.file(@source).hexdigest == @source_sha256

        @manifest = {
          schema_version: Storage::SCHEMA_VERSION, gem_version: VERSION, built_at: Time.now.utc.iso8601,
          source: { repository: REPOSITORY, revision: @revision, file: "input/word2.csv", sha256: @source_sha256,
            format: "JaponskiSlownik human CSV", format_version: parser.header[:version], date: parser.header[:date],
            url: "#{REPOSITORY}/blob/#{@revision}/input/word2.csv" },
          license: { identifier: "CC-BY-NC-SA-4.0", url: LICENSE_URL, attribution: "Słownik japońsko-polski © Fryderyk Mazurek",
            text: @license_text, sha256: Digest::SHA256.hexdigest(@license_text),
            attribution_urls: ["https://www.japonski-pomocnik.pl/info", "https://www.edrdg.org/edrdg/licence.html"],
            notice: "Derived from JaponskiSlownik; reorganized into an SQLite index. See upstream for underlying EDRDG data attribution." },
          counts: counts
        }
        database.execute("INSERT INTO metadata VALUES ('manifest', ?)", [JSON.generate(@manifest)])
      end
      statements.each(&:close)
      database.execute_batch("CREATE INDEX forms_lookup ON forms(kind, key, entry_id); CREATE INDEX forms_entry ON forms(entry_id); ANALYZE;")
      raise BuildError, "Built database failed integrity checks" unless database.get_first_value("PRAGMA integrity_check") == "ok" && database.execute("PRAGMA foreign_key_check").empty?
      database.close
      database = nil
      File.open(temporary.path, "r") { |file| file.fsync }
      if @replace
        File.rename(temporary.path, @destination)
      else
        File.link(temporary.path, @destination) # Atomic publication without overwriting another file.
        File.unlink(temporary.path)
      end
      @manifest
    ensure
      statements&.each { |statement| statement.close unless statement.closed? }
      database&.close
      FileUtils.rm_f([temporary&.path, temporary && "#{temporary.path}-journal"].compact)
    end
  end
end
