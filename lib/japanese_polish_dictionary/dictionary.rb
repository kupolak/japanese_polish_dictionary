# frozen_string_literal: true

require "monitor"

module JapanesePolishDictionary
  class Dictionary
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
        lemmas.each do |lemma|
          break if matches.length >= limit
          next if lemma == query

          # A surface reading (e.g. tabeta) must not filter a lemma (taberu).
          candidates = exact(lemma, reading: nil, limit: 100, match_type: "lemma")
          candidates.each do |candidate|
            matches << candidate unless matches.any? { |match| match.id == candidate.id }
            break if matches.length >= limit
          end
        end
        matches
      end
    end

    def prefix(query, reading: nil, limit: 20)
      query, limit = Normalization.query(query), Normalization.limit(limit)
      reading = Normalization.query(reading) if reading
      synchronize do
        # Binary ranges use the same NFC/kana keys as exact lookup; % and _ stay literal.
        sql = <<~SQL
          SELECT DISTINCT e.id, e.payload, e.common FROM entries e JOIN forms f ON f.entry_id = e.id
          WHERE (f.kind = 'written' AND f.key >= ? AND f.key < ?)
             OR (f.kind = 'reading' AND f.key >= ? AND f.key < ?)
          ORDER BY e.common DESC, e.id
        SQL
        @database.prepare(sql) do |statement|
          rows = statement.execute(query, query + "\u{10ffff}", Normalization.reading(query), Normalization.reading(query) + "\u{10ffff}")
          matches_from(rows, query: query, reading: reading, limit: limit, match_type: "prefix", prefix: true)
        end
      end
    end

    def search(query, limit: 20)
      query, limit = Normalization.query(query), Normalization.limit(limit)
      tokens = query.downcase.scan(/[\p{L}\p{N}]+/)
      return synchronize { [] } if tokens.empty?

      expression = tokens.map { |token| '"' + token + '"' }.join(" AND ")
      synchronize do
        sql = <<~SQL
          SELECT e.id, e.payload FROM polish JOIN entries e ON e.id = polish.entry_id
          WHERE polish MATCH ? ORDER BY bm25(polish), e.common DESC, e.id
        SQL
        @database.prepare(sql) do |statement|
          matches_from(statement.execute(expression), query: query, reading: nil, limit: limit, match_type: "polish", all_pairs: true)
        end
      end
    end

    def verify
      synchronize do
        integrity = @database.get_first_value("PRAGMA integrity_check")
        counts = @manifest.fetch(:counts)
        actual = { entries: @database.get_first_value("SELECT COUNT(*) FROM entries"), forms: @database.get_first_value("SELECT COUNT(*) FROM forms") }
        unless integrity == "ok" && @database.execute("PRAGMA foreign_key_check").empty? &&
            actual.all? { |key, value| value == counts[key] } && @database.get_first_value("SELECT COUNT(*) FROM polish") == counts[:entries]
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

    def synchronize(&block)
      @monitor.synchronize do
        raise ClosedError, "Dictionary is closed" if @database.closed?
        yield
      end
    rescue SQLite3::Exception => error
      raise DatabaseError, error.message
    end

    def hydrate(payload) = Entry.new(JSON.parse(payload, symbolize_names: true))

    def exact(query, reading:, limit:, match_type: "exact")
      rows = @database.execute(<<~SQL, [query, Normalization.reading(query)])
        SELECT DISTINCT e.id, e.payload, e.common FROM entries e JOIN forms f ON f.entry_id = e.id
        WHERE (f.kind = 'written' AND f.key = ?) OR (f.kind = 'reading' AND f.key = ?)
        ORDER BY e.common DESC, e.id
      SQL
      matches_from(rows, query: query, reading: reading, limit: limit, match_type: match_type)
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
