# frozen_string_literal: true

require "open-uri"
require "socket"
require "timeout"
require "tmpdir"
require "zlib"

module JapanesePolishDictionary
  # Rebuilds a database from an upstream release tag when it was built from a different revision.
  class Updater
    # ponytail: one unauthenticated page of tags (60 requests/hour per IP, 29 tags today);
    # add a token header or pagination if upstream outgrows either.
    TAGS_URL = "https://api.github.com/repos/dedyk/JaponskiSlownik/tags?per_page=100"
    RAW_URL = "https://raw.githubusercontent.com/dedyk/JaponskiSlownik"
    RELEASE_TAG = /\Arelease_\d{8}\z/
    SOURCE = "input/word2.csv"
    LICENSE = "LICENCE_japanese_polish_dictionary"
    FETCH = ->(url, options = {}) { URI.parse(url).open(options) }
    NETWORK_ERRORS = [OpenURI::HTTPError, SocketError, Timeout::Error, JSON::ParserError, Zlib::Error].freeze

    def self.call(**) = new(**).call

    # Upstream release tags mapped to their commit SHAs.
    def self.releases(fetch: FETCH)
      tags = JSON.parse(fetch.call(TAGS_URL).read)
      raise BuildError, "Unexpected upstream tag list" unless tags.is_a?(Array)

      tags.to_h { |tag| [tag["name"], tag.dig("commit", "sha")] }.select { |name, _| name.match?(RELEASE_TAG) }
    rescue *NETWORK_ERRORS => error
      raise BuildError, "Upstream download failed: #{error.message}"
    end

    # `progress` receives the build counts (see Builder); `download_progress` receives file:, bytes: and
    # total: (nil when the server does not say) while each file arrives.
    def initialize(database:, release: nil, progress: nil, download_progress: nil, fetch: FETCH)
      @database, @release, @progress, @download_progress, @fetch = database, release, progress, download_progress, fetch
    end

    def call
      releases = self.class.releases(fetch: @fetch)
      release = @release || releases.keys.max
      revision = releases[release] or raise BuildError, "Unknown upstream release #{release.inspect}"
      previous = built_revision
      return { updated: false, release: release, revision: revision } if previous == revision

      Dir.mktmpdir("jpdict-update-") do |directory|
        [SOURCE, LICENSE].each { |file| download("#{RAW_URL}/#{revision}/#{file}", File.join(directory, file)) }
        manifest = JapanesePolishDictionary.build(source: File.join(directory, SOURCE), database: @database,
          source_revision: revision, source_release: release, replace: File.exist?(@database), progress: @progress)
        { updated: true, release: release, previous_revision: previous, revision: revision, counts: manifest[:counts] }
      end
    end

    private

    def built_revision
      return unless File.exist?(@database)

      JapanesePolishDictionary.open(@database) { |dictionary| dictionary.manifest.dig(:source, :revision) }
    rescue DatabaseError
      nil # an older schema is rebuilt; the build still refuses a file that is not a dictionary
    end

    def download(url, path)
      FileUtils.mkdir_p(File.dirname(path))
      total = nil
      # Asking for gzip here, and not leaving it to Net::HTTP, keeps Content-Length and the progress in the same
      # bytes (compressed when the server compresses), so the total is exact.
      response = @fetch.call(url, "Accept-Encoding" => "gzip", content_length_proc: ->(length) { total = length },
        progress_proc: ->(bytes) { @download_progress&.call(file: File.basename(path), bytes: bytes, total: total) })
      gzip = response.respond_to?(:content_encoding) && response.content_encoding.include?("gzip")
      IO.copy_stream(gzip ? Zlib::GzipReader.new(response) : response, path)
    rescue *NETWORK_ERRORS => error
      raise BuildError, "Upstream download failed: #{error.message}"
    end
  end
end
