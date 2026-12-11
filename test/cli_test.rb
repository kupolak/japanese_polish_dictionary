# frozen_string_literal: true

require_relative "test_helper"
require "japanese_polish_dictionary/cli"
require "open3"
require "rbconfig"

class CLITest < Minitest::Test
  include Fixture

  # No test reads a dictionary in the real home directory.
  def setup
    @home, ENV["HOME"] = Dir.home, Dir.mktmpdir
    @no_color, ENV["NO_COLOR"] = ENV.fetch("NO_COLOR", nil), "1"
  end

  def teardown
    FileUtils.rm_rf(Dir.home)
    ENV["HOME"] = @home
    ENV["NO_COLOR"] = @no_color
  end

  # `keys` are typed at a terminal; without them the input is not one.
  def invoke(*arguments, terminal: false, keys: nil)
    output, errors, input = StringIO.new, StringIO.new, StringIO.new(keys.to_s)
    output.define_singleton_method(:tty?) { terminal }
    input.define_singleton_method(:tty?) { !keys.nil? }
    status = JapanesePolishDictionary::CLI.run(arguments, out: output, err: errors, input: input)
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
    lambda do |url, _options = {}|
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
      JapanesePolishDictionary::Updater::FETCH.stub(:call, ->(_url, _options = {}) { raise SocketError, "offline" }) do
        status, _output, errors = invoke("update", "--database", database)
        assert_equal 1, status
        assert_match(/Upstream download failed: offline/, errors)
      end
      assert_equal "e" * 40, JapanesePolishDictionary.open(database) { |dictionary| dictionary.manifest.dig(:source, :revision) }
    end
  end

  def test_default_database_bare_words_and_terminal_output
    status, _output, errors = invoke("info")
    assert_equal 1, status
    assert_match(%r{No dictionary at #{Dir.home}/.local/share/jpdict/dict.sqlite3; run jpdict update}, errors)
    with_source do |source, _database, license|
      assert_equal 0, invoke("build", "--source", source, "--revision", REVISION, "--license", license)[0]
    end
    assert_equal "kot", JSON.parse(invoke("猫")[1])[0].dig("senses", 0, "glosses", 0, "text")
    assert_equal 1, JSON.parse(invoke("kot")[1]).length
    assert_equal "猫【ねこ】, ネコ\ncommon\n\n1. kot; kotek\n   noun\n   Zwierzę domowe.\n", invoke("kot", terminal: true)[1]
    assert_equal "猫【ねこ】, ネコ\ncommon\n\n1. kot; kotek\n   noun\n   Zwierzę domowe.\n", invoke("ね", terminal: true)[1], "a bare word falls back to a prefix"
    assert_equal "No matches.\n", invoke("lookup", "ね", terminal: true)[1]
    assert_equal "[]\n", invoke("lookup", "--json", "ね", terminal: true)[1]
    assert_equal "はし\n\n1. most\n   noun\n\nはし\n\n1. pałeczki\n   noun\n", invoke("はし", terminal: true)[1], "no keyboard, no pager"
    paged = invoke("はし", terminal: true, keys: "\e[D\e[C\e[C\e[Dl\e[Bq")[1]
    assert_includes paged, "はし\r\n\r\n1. most\r\n   noun\r\n\r\n1/2   ← → results   ↑ ↓ scroll   / search   q quit"
    assert paged.end_with?("\e[?1049lはし\n\n1. pałeczki\n   noun\n"), "the open page stays on the screen"
    assert invoke("はし", terminal: true, keys: "/taberu\nq")[1].end_with?("\e[?1049l食べる【たべる】\ntaberu\n\n1. jeść\n   noun\n"), "/ looks up another word"
    assert invoke("はし", terminal: true, keys: "/nic\n")[1].end_with?("\e[?1049lNo matches.\n")
    assert_equal 30, JSON.parse(invoke("taberu")[1])[0]["id"]
    assert_equal "czasownik nidan dolny (-mu), archaiczny", JapanesePolishDictionary::Grammar.polish("Nidan verb (lower class) with 'mu' ending (archaic)")
    assert_equal "rzeczownik", JapanesePolishDictionary::Grammar.polish("noun (common) (futsuumeishi)")
    ENV.delete("NO_COLOR")
    assert_includes invoke("kot", terminal: true)[1], "\e[1;33m猫【ねこ】, ネコ\e[0m\n\e[32mcommon\e[0m\n\n\e[1m1.\e[0m kot; kotek\n   \e[35mnoun\e[0m"
  end

  def test_update_rebuilds_a_dictionary_from_an_older_schema
    with_source do |source, database, license|
      fetch = upstream(source, license, { "release_20260101" => "e" * 40 })
      JapanesePolishDictionary.update(database: database, fetch: fetch)
      SQLite3::Database.new(database) { |old| old.execute("PRAGMA user_version = 1") }
      error = assert_raises(JapanesePolishDictionary::DatabaseError) { JapanesePolishDictionary.open(database) }
      assert_match(/older version; rebuild it with jpdict update/, error.message)
      assert JapanesePolishDictionary.update(database: database, fetch: fetch)[:updated]
      assert_equal 7, JapanesePolishDictionary.open(database) { |dictionary| dictionary.verify[:entries] }
    end
  end

  def test_remove_deletes_a_dictionary_and_its_lock_but_no_other_file
    with_source do |source, database, license|
      assert_equal 0, invoke("build", "--source", source, "--database", database, "--revision", REVISION, "--license", license)[0]
      link = "#{database}.link"
      File.symlink(database, link)
      assert_equal 0, invoke("remove", "--database", link)[0]
      assert_path_exists database, "removing a link keeps the database it points to"
      status, output, errors = invoke("remove", "--database", database)
      assert_equal 0, status, errors
      assert_operator JSON.parse(output)["bytes"], :>, 0
      refute_path_exists database
      refute_path_exists "#{database}.lock"
      status, _output, errors = invoke("remove", "--database", database)
      assert_equal 1, status
      assert_match(/does not exist/, errors)
      assert_equal 1, invoke("remove", "--database", source)[0]
      assert_path_exists source, "a file that is not a dictionary stays"
      refute_path_exists "#{source}.lock"
    end
  end

  def test_progress_bar_draws_each_step_on_a_terminal_and_one_line_elsewhere
    terminal = StringIO.new
    terminal.define_singleton_method(:tty?) { true }
    now = 0.0
    bar = JapanesePolishDictionary::ProgressBar.new(terminal, clock: -> { now }, color: false)
    bar.update("Downloading word2.csv", 0.0, "0.0 / 21.6 MB")
    now = 10.0
    bar.update("Downloading word2.csv", 0.5, "10.8 / 21.6 MB")
    bar.update("Downloading word2.csv", 1.0, "21.6 / 21.6 MB") # too soon to redraw, still the text of the finished line
    bar.update("Building the dictionary", nil, "5 000 entries")
    bar.finish(done: false)
    lines = terminal.string.split("\n").map { |line| line.split("\r\e[2K").last }
    assert_equal "Downloading word2.csv  #{'━' * 30} 100%  21.6 / 21.6 MB  0:10", lines[0]
    assert_equal "Building the dictionary  #{'━' * 30}       5 000 entries  0:00", lines[1]
    assert_includes terminal.string, "#{'━' * 30}  50%  10.8 / 21.6 MB  0:10 left"

    plain = StringIO.new
    bar = JapanesePolishDictionary::ProgressBar.new(plain)
    3.times { |step| bar.update("Building the dictionary", step / 3.0, "") }
    bar.finish
    assert_equal "Building the dictionary...\n", plain.string
  end

  def test_update_reports_the_download_and_reads_a_gzip_response
    with_source do |source, database, license|
      fetch = lambda do |url, options = {}|
        next upstream(source, license, { "release_20260101" => "e" * 40 }).call(url) unless url.end_with?("word2.csv")

        body = StringIO.new(Zlib.gzip(File.binread(source)))
        body.define_singleton_method(:content_encoding) { ["gzip"] }
        options[:content_length_proc].call(body.size)
        options[:progress_proc].call(body.size)
        body
      end
      seen = []
      result = JapanesePolishDictionary.update(database: database, fetch: fetch, download_progress: ->(**step) { seen << step })
      assert_equal 7, result.dig(:counts, :entries)
      assert_equal [{ file: "word2.csv", bytes: Zlib.gzip(File.binread(source)).bytesize, total: Zlib.gzip(File.binread(source)).bytesize }], seen
    end
  end

  def test_executable_runs_in_a_real_ruby_process
    output, errors, status = Open3.capture3(RbConfig.ruby, "-Ilib", "exe/jpdict", "--version", chdir: File.expand_path("..", __dir__))
    assert status.success?, errors
    assert_equal JapanesePolishDictionary::VERSION, output.strip
  end
end
