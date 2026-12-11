# frozen_string_literal: true

require "monitor"

module JapanesePolishDictionary
  class Dictionary
    EXACT_SQL = <<~SQL
      SELECT DISTINCT e.id, e.payload, e.common FROM entries e JOIN forms f ON f.entry_id = e.id
      WHERE (f.kind = 'written' AND f.key = ?) OR (f.kind = 'reading' AND f.key = ?)
      ORDER BY e.common DESC, e.id
    SQL
    # Binary ranges use the same NFC/kana keys as exact lookup; % and _ stay literal.
    PREFIX_SQL = <<~SQL
      SELECT DISTINCT e.id, e.payload, e.common FROM entries e JOIN forms f ON f.entry_id = e.id
      WHERE (f.kind = 'written' AND f.key >= ? AND f.key < ?)
         OR (f.kind = 'reading' AND f.key >= ? AND f.key < ?)
      ORDER BY e.common DESC, e.id
    SQL
    ROMAJI_SQL = <<~SQL
      SELECT DISTINCT e.id, e.payload, e.common FROM entries e JOIN forms f ON f.entry_id = e.id
      WHERE f.kind = 'romaji' AND f.key = ? ORDER BY e.common DESC, e.id
    SQL
    POLISH_SQL = <<~SQL
      SELECT e.id, e.payload FROM polish JOIN entries e ON e.id = polish.entry_id
      WHERE polish MATCH ? ORDER BY bm25(polish), e.common DESC, e.id
    SQL
    RANGE_END = "\u{10ffff}"

    def initialize(path)
      @monitor = Monitor.new
      raise DatabaseError, "Dictionary database does not exist: #{path}" unless File.file?(path)

      @database = SQLite3::Database.new(path, readonly: true)
      @database.execute_batch("PRAGMA query_only = ON; PRAGMA trusted_schema = OFF;")
      Storage.validate!(@database)
      @manifest = Immutable.freeze(JSON.parse(@database.get_first_value("SELECT value FROM metadata WHERE key = 'manifest'"), symbolize_names: true))
    rescue SQLite3::Exception, JSON::ParserError, TypeError, DatabaseError => error
      @database&.close
      raise DatabaseError, "Cannot open dictionary: #{error.message}"
    end

    def manifest = synchronize { @manifest }

    def entry(id)
      id = Integer(id)
      synchronize do
        payload = @database.get_first_value("SELECT payload FROM entries WHERE id = ?", [id])
        payload && hydrate(payload)
      end
    end

    def lookup(query, reading: nil, lemmas: [], limit: 20)
      query, limit = Normalization.query(query), Normalization.limit(limit)
      reading = Normalization.query(reading) if reading
      lemmas = Array(lemmas).map { |lemma| Normalization.query(lemma) }.uniq
      raise ArgumentError, "At most 20 lemma candidates are supported" if lemmas.length > 20

      synchronize do
        matches = exact(query, reading: reading, limit: limit)
        (lemmas - [query]).each do |lemma|
          break if matches.length >= limit

          # A surface reading (e.g. tabeta) must not filter a lemma (taberu).
          candidates = exact(lemma, reading: nil, limit: 100, match_type: "lemma")
          matches = (matches + candidates).uniq(&:id).first(limit)
        end
        matches
      end
    end

    def prefix(query, reading: nil, limit: 20)
      query, limit = Normalization.query(query), Normalization.limit(limit)
      reading = Normalization.query(reading) if reading
      kana = Normalization.reading(query)
      synchronize do
        select(PREFIX_SQL, [query, query + RANGE_END, kana, kana + RANGE_END],
          query: query, reading: reading, limit: limit, match_type: "prefix", prefix: true)
      end
    end

    def search(query, limit: 20)
      query, limit = Normalization.query(query), Normalization.limit(limit)
      tokens = query.downcase.scan(/[\p{L}\p{N}]+/)
      return synchronize { [] } if tokens.empty?

      # Exact spelling first, then the same words without diacritics.
      expressions = [tokens.map { |token| %(meaning:"#{token}") }, tokens.map { |token| %(folded:"#{Normalization.fold(token)}") }]
      synchronize do
        expressions.flat_map do |terms|
          select(POLISH_SQL, [terms.join(" AND ")], query: query, reading: nil, limit: limit, match_type: "polish", all_pairs: true)
        end.uniq(&:id).first(limit)
      end
    end

    # Entries with a reading spelled this way in romaji; case, spaces and punctuation are ignored.
    def romaji(query, limit: 20)
      query, limit = Normalization.query(query), Normalization.limit(limit)
      synchronize { select(ROMAJI_SQL, [Normalization.romaji(query)], query: query, reading: nil, limit: limit, match_type: "romaji", all_pairs: true) }
    end

    def verify
      synchronize do
        integrity = @database.get_first_value("PRAGMA integrity_check")
        expected = @manifest.fetch(:counts)
        actual = %i[entries forms polish].to_h { |table| [table, @database.get_first_value("SELECT COUNT(*) FROM #{table}")] }
        consistent = actual == { entries: expected[:entries], forms: expected[:forms], polish: expected[:entries] }
        unless integrity == "ok" && @database.execute("PRAGMA foreign_key_check").empty? && consistent
          raise DatabaseError, "Dictionary integrity or manifest counts do not match"
        end

        { integrity: integrity, entries: actual[:entries], forms: actual[:forms] }
      end
    end

    def close
      @monitor.synchronize { @database.close unless @database.closed? }
      nil
    end

    private

    def synchronize(&)
      @monitor.synchronize do
        raise ClosedError, "Dictionary is closed" if @database.closed?

        yield
      end
    rescue SQLite3::Exception => error
      raise DatabaseError, error.message
    end

    def hydrate(payload) = Entry.new(JSON.parse(payload, symbolize_names: true))

    def exact(query, reading:, limit:, match_type: "exact")
      select(EXACT_SQL, [query, Normalization.reading(query)], query: query, reading: reading, limit: limit, match_type: match_type)
    end

    def select(sql, binds, **match_options)
      @database.prepare(sql) { |statement| matches_from(statement.execute(*binds), **match_options) }
    end

    def matches_from(rows, query:, reading:, limit:, match_type:, prefix: false, all_pairs: false)
      matches = []
      rows.each do |_id, payload, _common|
        entry = hydrate(payload)
        pairs = entry.pairs(query: all_pairs ? nil : query, reading: reading, prefix: prefix)
        next if pairs.empty?

        matches << Match.new(entry: entry, query: query, match_type: match_type, pairs: pairs)
        break if matches.length >= limit
      end
      matches
    end
  end
end
