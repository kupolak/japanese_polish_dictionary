# frozen_string_literal: true

require_relative "test_helper"

class HumanCSVTest < Minitest::Test
  include Fixture

  def test_preserves_nested_csv_and_relations_without_english_glosses
    with_source do |source, _database, _license|
      parser = JapanesePolishDictionary::HumanCSV.new(source)
      entries = parser.to_a
      assert_equal 7, entries.length
      assert_equal "1.10", parser.header[:version]
      assert_equal ["上手"], entries[1][:readings][0][:written_restrictions]
      assert entries[0][:readings][1][:no_kanji]
      assert_equal({ text: "znaczenie | z przecinkiem, i\nnową linią", type: "expl" }, entries.last[:senses][0][:glosses][0])
      assert_equal "word|origin", entries.last[:loanwords][0][:text]
      assert_equal 10, entries.last[:senses][0][:references][0][:entry_id]
      assert_equal [{ text: "Uwaga", type: "note" }], entries.last[:notes]
      refute_includes JSON.generate(entries), "English not retained"
    end
  end

  def test_rejects_corrupt_or_unsupported_input
    mutations = [
      ->(rows) { rows[0][1] = "2.0" },
      ->(rows) { rows[0][2] = "not-a-date" },
      ->(rows) { rows[2][0] = "UNKNOWN" },
      ->(rows) { rows[2][1] = "99" },
      ->(rows) { rows[2][10] = "editor proposal" },
      ->(rows) { rows[2].pop },
      ->(rows) { rows.pop },
      ->(rows) { rows.shift },
      ->(rows) { rows.insert(2, row("BEGIN", 99)) },
      ->(rows) { rows.insert(2, header) },
      ->(rows) { rows[3][6] = "不存在" },
      ->(rows) { rows.insert(2, row("SENSE_POL", 10, "bez sekcji wspólnej")) },
      ->(rows) { rows.insert(8, row("SENSE_POL", 10, "duplikat")) },
      ->(rows) { rows[3][3] = "bad\0text" }
    ]
    mutations.each do |mutation|
      rows = fixture_rows
      mutation.call(rows)
      with_source(rows) do |source, _database, _license|
        assert_raises(JapanesePolishDictionary::FormatError) { JapanesePolishDictionary::HumanCSV.new(source).to_a }
      end
    end
  end

  def test_invalid_utf8_and_missing_header_fail
    with_source([]) do |source, _database, _license|
      assert_raises(JapanesePolishDictionary::FormatError) { JapanesePolishDictionary::HumanCSV.new(source).to_a }
      File.binwrite(source, "HEADER,1.10,\xff,,,,,,,,\n")
      assert_raises(JapanesePolishDictionary::FormatError) { JapanesePolishDictionary::HumanCSV.new(source).to_a }
    end
  end
end
