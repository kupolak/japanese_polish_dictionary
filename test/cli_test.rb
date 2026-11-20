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

  def test_executable_runs_in_a_real_ruby_process
    output, errors, status = Open3.capture3(RbConfig.ruby, "-Ilib", "exe/jpdict", "--version", chdir: File.expand_path("..", __dir__))
    assert status.success?, errors
    assert_equal JapanesePolishDictionary::VERSION, output.strip
  end
end
