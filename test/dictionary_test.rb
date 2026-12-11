# frozen_string_literal: true

require_relative "test_helper"

class DictionaryTest < Minitest::Test
  include Fixture

  def test_exact_kana_and_written_lookup_preserve_no_kanji_readings
    with_dictionary do |dictionary|
      written = dictionary.lookup("猫").first
      assert_equal %w[kot kotek], written.meanings
      assert_equal [{ written: "猫", reading: "ねこ", sense_numbers: [1] }], written.pairs
      kana = dictionary.lookup("ネコ").first
      assert_equal(%w[ねこ ネコ], kana.pairs.map { |pair| pair[:reading] })
      assert_nil kana.pairs.last[:written]
      assert_equal "exact", written.match_type
    end
  end

  def test_does_not_mix_restricted_readings_or_senses
    with_dictionary do |dictionary|
      assert_equal ["zręczny"], dictionary.lookup("上手").first.meanings
      assert_equal ["biegły"], dictionary.lookup("こうしゅ").first.meanings
      assert_empty dictionary.lookup("上手", reading: "こうしゅ")
      assert_equal ["zręczny"], dictionary.lookup("上手", reading: "ジョウズ").first.meanings
      assert_equal 2, dictionary.entry(20).senses.length
    end
  end

  def test_homographs_remain_separate_and_lemma_reading_is_not_surface_reading
    with_dictionary do |dictionary|
      assert_equal [40, 41], dictionary.lookup("はし").map(&:id)
      result = dictionary.lookup("食べた", reading: "たべた", lemmas: %w[食べる 食べる]).first
      assert_equal "lemma", result.match_type
      assert_equal "食べる", result.query
      assert_equal ["jeść"], result.meanings
      assert_empty dictionary.lookup("食べた")
    end
  end

  def test_prefix_polish_search_and_quoted_queries
    with_dictionary do |dictionary|
      assert_equal [30], dictionary.prefix("食べ").map(&:id)
      assert_equal [40], dictionary.prefix("ハ", limit: 1).map(&:id)
      assert_empty dictionary.prefix("%")
      assert_equal [50], dictionary.prefix("ぱーせんと%").map(&:id)
      assert_empty dictionary.lookup("' OR 1=1 --")
      assert_empty dictionary.search("OR NOT \" *")
      assert_equal [50], dictionary.search("ŻÓŁĆ").map(&:id)
      assert_equal [50], dictionary.search("zolc").map(&:id), "diacritics are optional"
      assert_equal [10], dictionary.search("kot").map(&:id)
      assert_equal [30], dictionary.romaji("Ta-beru").map(&:id)
      assert_equal "romaji", dictionary.romaji("taberu").first.match_type
      assert_empty dictionary.romaji("tabe")
      assert_equal "polish", dictionary.search("kot").first.match_type
    end
  end

  def test_read_only_immutable_and_thread_safe_handle
    with_dictionary do |dictionary, database|
      assert_raises(FrozenError) { dictionary.entry(10).senses[0][:glosses] << "changed" }
      assert_raises(FrozenError) { dictionary.manifest[:counts][:entries] = 0 }
      threads = 4.times.map { Thread.new { 15.times.map { dictionary.lookup("猫").first.id } } }
      assert_equal [10], threads.flat_map(&:value).uniq
      assert_equal "ok", dictionary.verify[:integrity]
      assert_raises(SQLite3::ReadOnlyException) { dictionary.instance_variable_get(:@database).execute("DELETE FROM entries") }
      assert_equal 7, JapanesePolishDictionary.open(database) { |other| other.manifest[:counts][:entries] }
      assert_nil dictionary.entry(999)
      [0, 101, -1].each { |limit| assert_raises(ArgumentError) { dictionary.lookup("猫", limit: limit) } }
      ["", "a" * 201, "a\0"].each { |query| assert_raises(ArgumentError) { dictionary.lookup(query) } }
      dictionary.close
      dictionary.close
      assert_raises(JapanesePolishDictionary::ClosedError) { dictionary.lookup("猫") }
      assert_raises(JapanesePolishDictionary::ClosedError) { dictionary.search("!!!") }
    end
  end

  def test_block_closes_handle_on_exception_and_missing_or_foreign_database_is_rejected
    with_source do |_source, database, _license|
      assert_raises(JapanesePolishDictionary::DatabaseError) { JapanesePolishDictionary.open(database) }
      refute File.exist?(database)
      SQLite3::Database.new(database) { |db| db.execute("CREATE TABLE unrelated(id)") }
      assert_raises(JapanesePolishDictionary::DatabaseError) { JapanesePolishDictionary.open(database) }
    end
    with_dictionary do |_dictionary, database|
      captured = nil
      assert_raises(RuntimeError) do
        JapanesePolishDictionary.open(database) do |handle|
          captured = handle
          raise "example"
        end
      end
      assert_raises(JapanesePolishDictionary::ClosedError) { captured.entry(10) }
    end
  end

  def test_nfc_keys_match_decomposed_original_forms_without_rewriting_them
    original = "Cafe\u0301"
    rows = fixture_rows + [row("BEGIN", 70), row("KANJI", 70, original), reading(70, "か\u3099"),
      *sense(70, "próba normalizacji"), row("END", 70)]
    with_source(rows) do |source, database, license|
      build(source, database, license)
      JapanesePolishDictionary.open(database) do |dictionary|
        assert_equal original, dictionary.lookup("Café").first.pairs.first[:written]
        assert_equal "か\u3099", dictionary.lookup("ガ").first.pairs.first[:reading]
        assert_equal [70], dictionary.prefix("Café").map(&:id)
      end
    end
  end
end
