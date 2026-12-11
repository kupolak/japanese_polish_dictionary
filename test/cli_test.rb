# frozen_string_literal: true

require_relative "test_helper"
require "japanese_polish_dictionary/cli"
require "open3"
require "rbconfig"

class CLITest < Minitest::Test
  include Fixture

  def invoke(*arguments)
    output, errors = StringIO.new, StringIO.new
    status = JapanesePolishDictionary::CLI.run(arguments, out: output, err: errors)
    [status, output.string, errors.string]
  end

  def test_build_lookup_metadata_and_command_errors
    with_source do |source, database, license|
      status, output, errors = invoke("build", "--source", source, "--database", database, "--revision", REVISION, "--license", license)
      assert_equal 0, status, errors
      assert_equal 7, JSON.parse(output).dig("counts", "entries")
      status, output, errors = invoke("lookup", "--database", database, "猫")
      assert_equal 0, status, errors
      assert_equal "kot", JSON.parse(output)[0].dig("senses", 0, "glosses", 0, "text")
      assert_equal 0, invoke("info", "--database", database)[0]
      assert_equal 0, invoke("verify", "--database", database)[0]
      assert_equal 0, invoke("entry", "--database", database, "10")[0]
      assert_equal 1, invoke("lookup", "--database", database)[0]
      assert_equal 1, invoke("lookup", "--database", database, "猫", "extra")[0]
      assert_equal 1, invoke("build", "--database", database)[0]
    end
    assert_equal 1, invoke("unknown")[0]
    assert_equal 1, invoke("lookup", "猫")[0]
    assert_equal 0, invoke("build", "--help")[0]
    assert_equal 0, invoke("--version")[0]
  end

  def upstream(source, license, tags)
    lambda do |url|
      next StringIO.new(JSON.generate(tags.map { |name, sha| { name: name, commit: { sha: sha } } })) if url.include?("api.github.com")

      File.open(url.end_with?("word2.csv") ? source : license)
    end
  end

  def test_update_builds_the_newest_release_and_skips_when_current
    with_source do |source, database, license|
      tags = { "all_words" => "d" * 40, "release_20260101" => "e" * 40, "release_20260201" => "b" * 40 }
      fetch = upstream(source, license, tags)
      first = JapanesePolishDictionary.update(database: database, fetch: fetch)
      assert first[:updated]
      assert_equal ["release_20260201", "b" * 40, 7], [first[:release], first[:revision], first.dig(:counts, :entries)]
      refute JapanesePolishDictionary.update(database: database, fetch: fetch)[:updated]

      tags["release_20260301"] = "c" * 40
      second = JapanesePolishDictionary.update(database: database, fetch: fetch)
      assert_equal ["b" * 40, "c" * 40], second.values_at(:previous_revision, :revision)
      source_manifest = JapanesePolishDictionary.open(database) { |dictionary| dictionary.manifest[:source] }
      assert_equal ["release_20260301", "c" * 40], source_manifest.values_at(:release, :revision)
    end
  end

  def test_update_command_pins_a_release_and_reports_upstream_failures
    with_source do |source, database, license|
      tags = { "release_20260101" => "e" * 40, "release_20260201" => "b" * 40 }
      JapanesePolishDictionary::Updater::FETCH.stub(:call, upstream(source, license, tags)) do
        status, output, errors = invoke("update", "--database", database, "--release", "release_20260101")
        assert_equal 0, status, errors
        assert_equal ["release_20260101", "e" * 40], JSON.parse(output).values_at("release", "revision")
        status, _output, errors = invoke("update", "--database", database, "--release", "release_19990101")
        assert_equal 1, status
        assert_match(/Unknown upstream release/, errors)
      end
      JapanesePolishDictionary::Updater::FETCH.stub(:call, upstream(source, license, { "all_words" => "d" * 40 })) do
        assert_equal 1, invoke("update", "--database", database)[0]
      end
      JapanesePolishDictionary::Updater::FETCH.stub(:call, ->(_url) { raise SocketError, "offline" }) do
        status, _output, errors = invoke("update", "--database", database)
        assert_equal 1, status
        assert_match(/Upstream download failed: offline/, errors)
      end
      assert_equal "e" * 40, JapanesePolishDictionary.open(database) { |dictionary| dictionary.manifest.dig(:source, :revision) }
    end
  end

  def test_executable_runs_in_a_real_ruby_process
    output, errors, status = Open3.capture3(RbConfig.ruby, "-Ilib", "exe/jpdict", "--version", chdir: File.expand_path("..", __dir__))
    assert status.success?, errors
    assert_equal JapanesePolishDictionary::VERSION, output.strip
  end
end
