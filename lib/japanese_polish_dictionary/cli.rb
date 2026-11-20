# frozen_string_literal: true

require "optparse"

module JapanesePolishDictionary
  class CLI
    def self.run(arguments, out: $stdout, err: $stderr)
      new(out, err).run(arguments.dup)
    end

    def initialize(out, err)
      @out, @err = out, err
    end

    def run(arguments)
      command = arguments.shift
      if command.nil? || ["help", "--help", "-h"].include?(command)
        @out.puts("Usage: jpdict <build|lookup|prefix|search|entry|info|verify> [options] [query]\nRun jpdict <command> --help for options. Data is built separately; no dictionary is bundled.")
        return 0
      end
      if ["--version", "version"].include?(command)
        @out.puts(VERSION)
        return 0
      end
      raise ArgumentError, "Unknown command #{command.inspect}" unless %w[build lookup prefix search entry info verify].include?(command)

      options = { limit: 20, lemmas: [] }
      parser = OptionParser.new do |opts|
        opts.banner = "Usage: jpdict #{command} --database FILE [options]#{%w[lookup prefix search entry].include?(command) ? ' QUERY' : ''}"
        opts.on("--database FILE", "SQLite dictionary path (required)") { |value| options[:database] = value }
        if command == "build"
          opts.on("--source FILE", "Upstream input/word2.csv") { |value| options[:source] = value }
          opts.on("--revision SHA", "Full upstream Git commit SHA") { |value| options[:source_revision] = value }
          opts.on("--license FILE", "Upstream dictionary license notice") { |value| options[:license_path] = value }
          opts.on("--expected-sha256 HASH", "Expected SHA-256 of the source CSV") { |value| options[:expected_sha256] = value }
          opts.on("--replace", "Atomically replace an existing dictionary") { options[:replace] = true }
        else
          opts.on("--limit NUMBER", Integer, "Maximum results, 1–100 (default 20)") { |value| options[:limit] = value } if %w[lookup prefix search].include?(command)
          opts.on("--reading KANA", "Restrict the exact surface reading") { |value| options[:reading] = value } if %w[lookup prefix].include?(command)
          opts.on("--lemma TEXT", "Tokenizer lemma candidate (repeatable)") { |value| options[:lemmas] << value } if command == "lookup"
        end
        opts.on("-h", "--help", "Show command help") { @out.puts(opts); return 0 }
      end
      parser.parse!(arguments)
      raise ArgumentError, "--database is required" unless options[:database]
      if command == "build"
        raise ArgumentError, "--source and --revision are required" unless options[:source] && options[:source_revision]
        raise ArgumentError, "Unexpected positional arguments" unless arguments.empty?

        options.delete(:limit)
        options.delete(:lemmas)
        options[:progress] = ->(counts) { @err.puts("Indexed #{counts[:entries]} entries...") }
        result = JapanesePolishDictionary.build(**options)
      else
        needs_query = %w[lookup prefix search entry].include?(command)
        raise ArgumentError, "#{needs_query ? 'One query is required' : 'Unexpected positional arguments'}" unless arguments.length == (needs_query ? 1 : 0)

        result = JapanesePolishDictionary.open(options[:database]) do |dictionary|
          case command
          when "lookup" then dictionary.lookup(arguments[0], reading: options[:reading], lemmas: options[:lemmas], limit: options[:limit]).map(&:to_h)
          when "prefix" then dictionary.prefix(arguments[0], reading: options[:reading], limit: options[:limit]).map(&:to_h)
          when "search" then dictionary.search(arguments[0], limit: options[:limit]).map(&:to_h)
          when "entry" then dictionary.entry(arguments[0])&.to_h
          when "info" then dictionary.manifest
          when "verify" then dictionary.verify
          end
        end
      end
      @out.puts(JSON.pretty_generate(result))
      0
    rescue Error, OptionParser::ParseError, ArgumentError, SystemCallError => error
      @err.puts("jpdict: #{error.message}")
      1
    end
  end
end
