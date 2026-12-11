# frozen_string_literal: true

require "optparse"
require_relative "cli/card"
require_relative "cli/grammar"
require_relative "cli/pager"
require_relative "cli/progress_bar"

module JapanesePolishDictionary
  class CLI
    MATCH_COMMANDS = %w[find lookup prefix search romaji].freeze
    QUERY_COMMANDS = (MATCH_COMMANDS + %w[entry]).freeze
    COMMANDS = (%w[build update] + QUERY_COMMANDS + %w[info verify remove]).freeze
    DEFAULT_DATABASE = "~/.local/share/jpdict/dict.sqlite3"
    JAPANESE = /[\p{Han}\p{Hiragana}\p{Katakana}]/
    USAGE = <<~TEXT.freeze
      Usage: jpdict WORD
             jpdict <#{COMMANDS.join('|')}> [options] [query]

        jpdict update     download the dictionary, or update it (run this first)
        jpdict 食べる     Japanese: the exact word, or else the words that start with it
        jpdict jesc       Polish: whole words; diacritics are optional
        jpdict taberu     romaji, when it is not a Polish word
        jpdict kot | jq   a pipe or --json gets JSON

      In a terminal: ← → turn the results, ↑ ↓ scroll a long one, / asks for another word, q quits.
      jpdict <command> --help lists the options of a command.
    TEXT

    def self.run(arguments, out: $stdout, err: $stderr, input: $stdin)
      new(out, err, input).run(arguments.dup)
    end

    def initialize(out, err, input)
      @out, @err, @input = out, err, input
    end

    def run(arguments)
      command = arguments.shift
      return print(USAGE) if command.nil? || %w[help --help -h].include?(command)
      return print(VERSION) if %w[version --version].include?(command)

      options = {}
      command = arguments.unshift(command) && "find" unless COMMANDS.include?(command) || command.start_with?("-")
      raise ArgumentError, "Unknown command #{command.inspect}" unless COMMANDS.include?(command)

      parser = parser(command, options)
      parser.parse!(arguments)
      return print(parser) if options[:help]

      validate!(command, options, arguments)
      result = execute(command, options, arguments.first)
      return print(human(result, options)) if human?(command, options)

      print(JSON.pretty_generate(result.is_a?(Array) ? result.map(&:to_h) : result))
    rescue Error, OptionParser::ParseError, ArgumentError, SystemCallError => error
      @err.puts("jpdict: #{error.message}")
      1
    end

    private

    def print(text)
      @out.puts(text)
      0
    end

    # In a terminal, matches are short text, one at a time when the keyboard can page through them;
    # a pipe or --json gets the full JSON.
    def human?(command, options)
      MATCH_COMMANDS.include?(command) && !options[:json] && @out.respond_to?(:tty?) && @out.tty?
    end

    def human(matches, options)
      pages = cards(matches)
      return pages.join("\n\n") unless pages.length > 1 && @input.respond_to?(:tty?) && @input.tty?

      # A word typed in the pager is looked up like a bare word; what is wrong with it is shown as its page.
      search = lambda do |word|
        cards(execute("find", options, word))
      rescue Error, ArgumentError => error
        [error.message]
      end
      Pager.new(pages, search: search, input: @input, output: @out, color: color?).call
    end

    def cards(matches)
      return ["No matches."] if matches.empty?

      matches.map { |match| Card.render(match, color: color?) }
    end

    def color? = !ENV.key?("NO_COLOR")

    def parser(command, options)
      OptionParser.new do |opts|
        opts.banner = "Usage: jpdict #{command} [options]#{' QUERY' if QUERY_COMMANDS.include?(command)}"
        opts.on("--database FILE", "SQLite dictionary path (default: #{DEFAULT_DATABASE})") { |value| options[:database] = value }
        if command == "build"
          opts.on("--source FILE", "Upstream input/word2.csv") { |value| options[:source] = value }
          opts.on("--revision SHA", "Full upstream Git commit SHA") { |value| options[:source_revision] = value }
          opts.on("--license FILE", "Upstream dictionary license notice") { |value| options[:license_path] = value }
          opts.on("--expected-sha256 HASH", "Expected SHA-256 of the source CSV") { |value| options[:expected_sha256] = value }
          opts.on("--replace", "Atomically replace an existing dictionary") { options[:replace] = true }
        end
        opts.on("--release TAG", "Upstream release tag (default: newest)") { |value| options[:release] = value } if command == "update"
        if MATCH_COMMANDS.include?(command)
          opts.on("--limit NUMBER", Integer, "Maximum results, 1–100 (default 20)") { |value| options[:limit] = value }
          opts.on("--json", "Print JSON even in a terminal") { options[:json] = true }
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
      unless options[:database]
        options[:database] = File.expand_path(DEFAULT_DATABASE)
        unless %w[build update].include?(command) || File.file?(options[:database])
          raise Error, "No dictionary at #{options[:database]}; run jpdict update to download it"
        end
      end
      raise ArgumentError, "--source and --revision are required" if command == "build" && !(options[:source] && options[:source_revision])

      if QUERY_COMMANDS.include?(command)
        raise ArgumentError, "One query is required" unless arguments.length == 1
      else
        raise ArgumentError, "Unexpected positional arguments" unless arguments.empty?
      end
    end

    def execute(command, options, query)
      case command
      when "build" then with_progress { |progress| JapanesePolishDictionary.build(**options, progress: progress[:build]) }
      when "update"
        with_progress { |progress| JapanesePolishDictionary.update(**options, progress: progress[:build], download_progress: progress[:download]) }
      when "remove" then JapanesePolishDictionary.remove(**options)
      else JapanesePolishDictionary.open(options[:database]) { |dictionary| read(dictionary, command, options, query) }
      end
    end

    # Yields the callbacks that draw the download and build progress on the error stream.
    def with_progress
      bar = ProgressBar.new(@err)
      megabytes = ->(bytes) { format("%.1f", bytes / 1_000_000.0) }
      build = ->(counts) { bar.update("Building the dictionary", counts[:fraction], "#{counts[:entries].to_s.gsub(/\B(?=(\d{3})+\z)/, ' ')} entries") }
      done = false
      result = yield(
        build: build,
        download: lambda do |file:, bytes:, total:|
          next if total && total < 100_000 # the license notice arrives at once

          bar.update("Downloading #{file}", total && bytes.fdiv(total), total ? "#{megabytes[bytes]} / #{megabytes[total]} MB" : "#{megabytes[bytes]} MB")
        end
      )
      build.call(result[:counts].merge(fraction: 1.0)) if result[:counts] # the exact total on the finished line
      done = true
      result
    ensure
      bar.finish(done: done)
    end

    def read(dictionary, command, options, query)
      limit = options.fetch(:limit, 20)
      case command
      when "find" then find(dictionary, query, limit)
      when "lookup" then dictionary.lookup(query, reading: options[:reading], lemmas: options.fetch(:lemmas, []), limit: limit)
      when "romaji" then dictionary.romaji(query, limit: limit)
      when "prefix" then dictionary.prefix(query, reading: options[:reading], limit: limit)
      when "search" then dictionary.search(query, limit: limit)
      when "entry" then dictionary.entry(query)&.to_h
      when "info" then dictionary.manifest
      when "verify" then dictionary.verify
      end
    end

    # A bare word: Japanese exactly and then by prefix; anything else in Polish and then as romaji.
    def find(dictionary, query, limit)
      if query.match?(JAPANESE)
        dictionary.lookup(query, limit: limit).then { |matches| matches.empty? ? dictionary.prefix(query, limit: limit) : matches }
      else
        (dictionary.search(query, limit: limit) + dictionary.romaji(query, limit: limit)).uniq(&:id).first(limit)
      end
    end
  end
end
