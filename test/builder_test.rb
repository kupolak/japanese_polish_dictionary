# frozen_string_literal: true

require_relative "test_helper"

class BuilderTest < Minitest::Test
  include Fixture

  def test_embeds_provenance_checksums_license_and_counts
    with_source do |source, database, license|
      manifest = build(source, database, license, expected_sha256: Digest::SHA256.file(source).hexdigest)
      assert_equal REVISION, manifest[:source][:revision]
      assert_equal Digest::SHA256.file(source).hexdigest, manifest[:source][:sha256]
      assert_equal "CC-BY-NC-SA-4.0", manifest[:license][:identifier]
      assert_equal File.read(license), manifest[:license][:text]
      assert_equal 7, manifest[:counts][:entries]
      assert_equal 8, manifest[:counts][:polish_senses]
      JapanesePolishDictionary.open(database) { |dictionary| assert_equal manifest, dictionary.manifest }
    end
  end

  def test_requires_explicit_replace_and_preserves_previous_database_on_failure
    with_source do |source, database, license|
      build(source, database, license)
      original = Digest::SHA256.file(database).hexdigest
      assert_raises(JapanesePolishDictionary::BuildError) { build(source, database, license) }
      File.open(source, "a") { |file| file.puts("UNKNOWN,999,,,,,,,,,") }
      assert_raises(JapanesePolishDictionary::FormatError) { build(source, database, license, replace: true) }
      assert_equal original, Digest::SHA256.file(database).hexdigest
      assert_empty Dir[File.join(File.dirname(database), ".jpdict-*")]
    end
  end

  def test_existing_readers_keep_working_after_atomic_replacement
    with_dictionary do |old, database, source, license|
      rows = fixture_rows
      rows.find { |values| values[0] == "SENSE_POL" && values[1] == "10" }[2] = "nowy kot"
      File.write(source, rows.map { |values| CSV.generate_line(values) }.join)
      build(source, database, license, replace: true)
      assert_equal ["kot", "kotek"], old.lookup("猫").first.meanings
      JapanesePolishDictionary.open(database) { |new_dictionary| assert_equal ["nowy kot"], new_dictionary.lookup("猫").first.meanings }
    end
  end

  def test_duplicate_ids_empty_source_and_untranslated_entries
    with_source(fixture_rows + fixture_rows[1..]) do |source, database, license|
      assert_raises(JapanesePolishDictionary::BuildError) { build(source, database, license) }
      refute File.exist?(database)
    end
    with_source([header]) do |source, database, license|
      assert_raises(JapanesePolishDictionary::BuildError) { build(source, database, license) }
    end
    rows = fixture_rows
    rows.find { |values| values[0] == "SENSE_POL" && values[1] == "30" }[2] = ""
    with_source(rows) do |source, database, license|
      manifest = build(source, database, license)
      assert_equal 1, manifest[:counts][:skipped_entries]
      assert_equal 6, manifest[:counts][:entries]
    end
  end

  def test_bad_checksum_revision_license_foreign_output_and_symlink
    with_source do |source, database, license|
      assert_raises(JapanesePolishDictionary::BuildError) { build(source, database, license, expected_sha256: "0" * 64) }
      assert_raises(ArgumentError) { build(source, database, license, source_revision: "master") }
      SQLite3::Database.new(database) { |db| db.execute("CREATE TABLE unrelated(id)") }
      assert_raises(JapanesePolishDictionary::DatabaseError) { build(source, database, license, replace: true) }
      File.unlink(database)
      File.symlink(source, database)
      assert_raises(JapanesePolishDictionary::BuildError) { build(source, database, license, replace: true) }
      File.unlink(database)
      File.write(license, "different license")
      assert_raises(JapanesePolishDictionary::BuildError) { build(source, database, license) }
    end
  end

  def test_input_changed_during_streaming_aborts_without_replacing_the_old_dictionary
    with_source do |source, database, license|
      build(source, database, license)
      previous = Digest::SHA256.file(database).hexdigest
      File.open(source, "w") do |file|
        file.write(CSV.generate_line(header))
        5_000.times do |index|
          id = 100_000 + index
          [row("BEGIN", id), reading(id, "ねこ#{index}"), row("SENSE_COMMON", id),
            row("SENSE_POL", id, "próba"), row("END", id)].each { |values| file.write(CSV.generate_line(values)) }
        end
      end
      progress_calls = []
      callback = lambda do |counts|
        progress_calls << counts[:entries]
        File.open(source, "a") { |file| file.write(CSV.generate_line(Array.new(11, ""))) }
      end
      error = assert_raises(JapanesePolishDictionary::BuildError) { build(source, database, license, replace: true, progress: callback) }
      assert_match(/Source changed/, error.message)
      assert_equal [5_000], progress_calls
      assert_equal previous, Digest::SHA256.file(database).hexdigest
      assert_empty Dir[File.join(File.dirname(database), ".jpdict-*")]
    end
  end
end
