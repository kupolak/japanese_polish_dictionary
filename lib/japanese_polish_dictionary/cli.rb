# frozen_string_literal: true

require "optparse"

module JapanesePolishDictionary
  class CLI
    QUERY_COMMANDS = %w[lookup prefix search entry].freeze
    COMMANDS = (%w[build update] + QUERY_COMMANDS + %w[info verify]).freeze
    USAGE = "Usage: jpdict <#{COMMANDS.join('|')}> [options] [query]\n" \
            "Run jpdict <command> --help for options. Data is built separately; no dictionary is bundled.".freeze

    def self.run(arguments, out: $stdout, err: $stderr)
      new(out, err).run(arguments.dup)
    end

    def initialize(out, err)
      @out, @err = out, err
    end

    def run(arguments)
      command = arguments.shift
      return print(USAGE) if command.nil? || %w[help --help -h].include?(command)
      return print(VERSION) if %w[version --version].include?(command)
      raise ArgumentError, "Unknown command #{command.inspect}" unless COMMANDS.include?(command)

      options = {}
      parser = parser(command, options)
      parser.parse!(arguments)
      return print(parser) if options[:help]

      validate!(command, options, arguments)
      print(JSON.pretty_generate(execute(command, options, arguments.first)))
    rescue Error, OptionParser::ParseError, ArgumentError, SystemCallError => error
      @err.puts("jpdict: #{error.message}")
      1
    end

    private

    def print(text)
      @out.puts(text)
      0
    end

    def parser(command, options)
      OptionParser.new do |opts|
        opts.banner = "Usage: jpdict #{command} --database FILE [options]#{' QUERY' if QUERY_COMMANDS.include?(command)}"
        opts.on("--database FILE", "SQLite dictionary path (required)") { |value| options[:database] = value }
        if command == "build"
          opts.on("--source FILE", "Upstream input/word2.csv") { |value| options[:source] = value }
          opts.on("--revision SHA", "Full upstream Git commit SHA") { |value| options[:source_revision] = value }
          opts.on("--license FILE", "Upstream dictionary license notice") { |value| options[:license_path] = value }
          opts.on("--expected-sha256 HASH", "Expected SHA-256 of the source CSV") { |value| options[:expected_sha256] = value }
          opts.on("--replace", "Atomically replace an existing dictionary") { options[:replace] = true }
        end
        opts.on("--release TAG", "Upstream release tag (default: newest)") { |value| options[:release] = value } if command == "update"
        if %w[lookup prefix search].include?(command)
          opts.on("--limit NUMBER", Integer, "Maximum results, 1–100 (default 20)") { |value| options[:limit] = value }
        end
        opts.on("--reading KANA", "Restrict the exact surface reading") { |value| options[:reading] = value } if %w[lookup prefix].include?(command)
        opts.on("--lemma TEXT", "Tokenizer lemma candidate (repeatable)") { |value| (options[:lemmas] ||= []) << value } if command == "lookup"
        opts.on("-h", "--help", "Show command help") do
          options[:help] = true
          opts.terminate
        end
      end
    end

    def validate!(command, options, arguments)
      raise ArgumentError, "--database is required" unless options[:database]
      raise ArgumentError, "--source and --revision are required" if command == "build" && !(options[:source] && options[:source_revision])

      if QUERY_COMMANDS.include?(command)
        raise ArgumentError, "One query is required" unless arguments.length == 1
      else
        raise ArgumentError, "Unexpected positional arguments" unless arguments.empty?
      end
    end

    def execute(command, options, query)
      progress = ->(counts) { @err.puts("Indexed #{counts[:entries]} entries...") }
      case command
      when "build" then JapanesePolishDictionary.build(**options, progress: progress)
      when "update" then JapanesePolishDictionary.update(**options, progress: progress)
      else JapanesePolishDictionary.open(options[:database]) { |dictionary| read(dictionary, command, options, query) }
      end
    end

    def read(dictionary, command, options, query)
      limit = options.fetch(:limit, 20)
      case command
      when "lookup" then dictionary.lookup(query, reading: options[:reading], lemmas: options.fetch(:lemmas, []), limit: limit).map(&:to_h)
      when "prefix" then dictionary.prefix(query, reading: options[:reading], limit: limit).map(&:to_h)
      when "search" then dictionary.search(query, limit: limit).map(&:to_h)
      when "entry" then dictionary.entry(query)&.to_h
      when "info" then dictionary.manifest
      when "verify" then dictionary.verify
      end
    end
  end
end
