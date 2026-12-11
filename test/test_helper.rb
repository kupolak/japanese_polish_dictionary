# frozen_string_literal: true

require "minitest/autorun"
require "minitest/mock"
require "tmpdir"
require "stringio"
require "japanese_polish_dictionary"

module Fixture
  REVISION = "a" * 40
  LICENSE = "Słownik japońsko-polski (c) by Fryderyk Mazurek\nCreative Commons Attribution-NonCommercial-ShareAlike 4.0 International License.\n"

  def row(type, id, *fields)
    values = [type, id.to_s, *fields]
    raise "Fixture row too wide" if values.length > 11

    values + Array.new(11 - values.length, "")
  end

  def header = row("HEADER", "1.10", "2026-01-01")

  def reading(id, text, restricted: "", no_kanji: false, romaji: "")
    row("READING", id, "HIRAGANA", text, romaji, no_kanji ? "NO_KANJI" : "-", restricted, "", "")
  end

  def sense(id, gloss, written: "", reading: "", notes: "")
    [row("SENSE_COMMON", id, written, reading, "noun", "", "", "", ""),
      row("SENSE_ENG", id, "English not retained", ""),
      row("SENSE_POL", id, gloss, notes)]
  end

  def fixture_rows
    [header,
      row("BEGIN", 10), row("KANJI", 10, "猫", "", "ichi1"), reading(10, "ねこ"), reading(10, "ネコ", no_kanji: true),
      *sense(10, "kot\nkotek", notes: "Zwierzę domowe."), row("END", 10),
      row("BEGIN", 20), row("KANJI", 20, "上手"), row("KANJI", 20, "巧手"),
      reading(20, "じょうず", restricted: "上手"), reading(20, "こうしゅ", restricted: "巧手"),
      *sense(20, "zręczny", written: "上手", reading: "じょうず"),
      *sense(20, "biegły", written: "巧手", reading: "こうしゅ"), row("END", 20),
      row("BEGIN", 30), row("KANJI", 30, "食べる"), reading(30, "たべる", romaji: "taberu"), *sense(30, "jeść"), row("END", 30),
      row("BEGIN", 40), reading(40, "はし"), *sense(40, "most"), row("END", 40),
      row("BEGIN", 41), reading(41, "はし"), *sense(41, "pałeczki"), row("END", 41),
      row("BEGIN", 50), reading(50, "ぱーせんと%_"), *sense(50, "żółć"), row("END", 50),
      row("BEGIN", 60), reading(60, "めた"),
      row("COMMON", 60, CSV.generate_line(["-", "y", "eng", "word|origin"], col_sep: "|").strip),
      row("INFO_POL", 60, "Uwaga|note"),
      row("SENSE_COMMON", 60, "", "", "noun", "see|-|10|1|猫|ねこ|猫", "linguistics", "", ""),
      row("SENSE_POL", 60, CSV.generate_line(["znaczenie | z przecinkiem, i\nnową linią", "expl"], col_sep: "|").strip, "notatka"),
      row("END", 60)]
  end

  def with_source(rows = fixture_rows)
    Dir.mktmpdir("jpdict-test-") do |directory|
      source = File.join(directory, "word2.csv")
      File.write(source, rows.map { |values| CSV.generate_line(values) }.join, encoding: "UTF-8")
      license = File.join(directory, "license.txt")
      File.write(license, LICENSE, encoding: "UTF-8")
      database = File.join(directory, "dictionary.sqlite3")
      yield(source, database, license)
    end
  end

  def build(source, database, license, **)
    JapanesePolishDictionary.build(source: source, database: database, source_revision: REVISION, license_path: license, **)
  end

  def with_dictionary
    with_source do |source, database, license|
      build(source, database, license)
      JapanesePolishDictionary.open(database) { |dictionary| yield dictionary, database, source, license }
    end
  end
end
