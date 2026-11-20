# JapanesePolishDictionary

A standalone Ruby gem for offline Japanese–Polish dictionary lookup, built from [dedyk/JaponskiSlownik](https://github.com/dedyk/JaponskiSlownik).

Version 0.1.0 imports the released `input/word2.csv` format into a separate SQLite file. It preserves source IDs, written forms, readings, sense restrictions, Polish glosses and notes, usage labels, loanwords, and cross-references. It supports exact lookup, tokenizer-supplied lemmas, Japanese prefix lookup, and Polish word search.

The library has no dependency on Hanami, Rails, PostgreSQL, or Yomi. Yomi integration is a separate next step.

## Requirements and installation

Ruby 3.3 or newer, Bundler, and the `sqlite3` and `csv` gems. SQLite must support FTS5; the tested precompiled `sqlite3` gem includes it.

From this repository:

```sh
bundle install
bundle exec rake test
mkdir -p pkg
gem build japanese_polish_dictionary.gemspec --output pkg/japanese_polish_dictionary-0.1.0.gem
gem install --local pkg/japanese_polish_dictionary-0.1.0.gem
```

After installation, use `jpdict`. During development, use `bundle exec ruby exe/jpdict` instead. The gem has not been published to RubyGems.

## Build the dictionary

Download the [tested upstream archive](https://github.com/dedyk/JaponskiSlownik/archive/6e73b0a6a5aec31d4d91d5808e84397a3f8c145c.zip) and extract `input/word2.csv` and `LICENCE_japanese_polish_dictionary`. Keep their relative paths: the importer finds the license one directory above `input/`.

```sh
jpdict build \
  --source /path/to/JaponskiSlownik/input/word2.csv \
  --database data/japanese_polish_dictionary.sqlite3 \
  --revision 6e73b0a6a5aec31d4d91d5808e84397a3f8c145c \
  --expected-sha256 765bf26dc55f064398ce1d41953f19829c41a3391946820c95411a02770d11aa

jpdict verify --database data/japanese_polish_dictionary.sqlite3
jpdict info --database data/japanese_polish_dictionary.sqlite3
```

The tested snapshot contains **178,932 entries, 214,010 Polish senses, and 413,693 Polish glosses**. The generated SQLite file is about 219 MiB. Downloaded sources and generated data are excluded from Git and the gem package.

The importer requires a full commit SHA as provenance. It checks the input hash if `--expected-sha256` is provided; a revision label alone does not authenticate the file. Unsupported formats, invalid IDs or restrictions, and unexpected editor columns fail with an error. Entries without Polish glosses are counted and skipped. English glosses and English notes are not imported.

Builds use a temporary file and publish only after parsing and integrity checks succeed. Existing output is protected by default. Use `--replace` to atomically replace an existing dictionary; a failed build retains the old database. Already-open handles continue reading the old file, so reopen them after a successful update. Builds require free space for the new file in addition to any existing dictionary and source files. `--license FILE` can specify the upstream notice explicitly.

## Ruby API

```ruby
require "japanese_polish_dictionary"

JapanesePolishDictionary.open("data/japanese_polish_dictionary.sqlite3") do |dictionary|
  matches = dictionary.lookup("食べる", reading: "たべる")
  match = matches.first
  match.id         # => 1358280, stable upstream entry ID
  match.meanings   # => ["jeść", "spożywać", ...]
  match.pairs      # permitted written/reading pairs and their sense numbers
  match.senses     # applicable Polish senses, including notes and usage labels
  match.entry      # complete canonical entry, including other readings/senses
  match.to_h       # JSON-ready result

  # The caller supplies lemmas from a tokenizer. The gem does not analyze grammar.
  dictionary.lookup("食べた", reading: "たべた", lemmas: ["食べる"])
  dictionary.prefix("食べ", limit: 10)
  dictionary.search("jeść", limit: 10)
  dictionary.entry(1358280)
  dictionary.manifest
  dictionary.verify
end
```

For programmatic builds:

```ruby
JapanesePolishDictionary.build(
  source: "/path/to/JaponskiSlownik/input/word2.csv",
  database: "data/japanese_polish_dictionary.sqlite3",
  source_revision: "6e73b0a6a5aec31d4d91d5808e84397a3f8c145c",
  expected_sha256: "765bf26dc55f064398ce1d41953f19829c41a3391946820c95411a02770d11aa",
  replace: false
)
```

### Lookup behavior

- Written forms use Unicode NFC. Readings additionally fold katakana to hiragana for lookup; the original spelling remains in results. Half-width kana and romaji are not normalized or searched.
- Readings restricted to particular written forms and senses restricted to particular written/reading forms remain separate. `NO_KANJI` readings have no written partner. Homographs remain separate entries.
- `lookup` returns exact matches first, then lemma candidates in caller order, deduplicated by source ID. A surface reading does not filter a lemma's different reading. An exact result for an entry takes precedence over a lemma result for the same entry.
- Results expose `match_type` (`exact`, `lemma`, `prefix`, or `polish`) and the query that matched. Japanese matches are ordered by presence of source priority tags, then source ID; this is not a contextual probability score.
- `search` performs literal, case-insensitive Polish whole-word search. All words must occur in an entry's Polish glosses. Diacritics matter: `żółć` differs from `zolc`. It is not a Polish stemmer and does not search notes or Japanese forms. Reverse matches retain the entry's applicable Polish senses, not just the gloss containing the query.
- Empty, control-containing, or over-200-character queries are rejected. Limits are 1–100. No match returns `[]`; an unknown entry ID returns `nil`.

Entries, result pairs, and manifests are immutable. A dictionary handle serializes access to its read-only SQLite connection and may be shared by threads. The block API closes it automatically; otherwise call `close`. Open a new handle in each process after forking. There is no corpus loaded into Ruby memory at startup.

## Command line

Commands emit UTF-8 JSON to stdout. Build progress and errors go to stderr. Errors exit with status 1; a successful empty result exits with status 0.

```sh
jpdict lookup --database data/japanese_polish_dictionary.sqlite3 --reading たべる 食べる
jpdict lookup --database data/japanese_polish_dictionary.sqlite3 --lemma 食べる 食べた
jpdict prefix --database data/japanese_polish_dictionary.sqlite3 --limit 10 食べ
jpdict search --database data/japanese_polish_dictionary.sqlite3 jeść
jpdict entry --database data/japanese_polish_dictionary.sqlite3 1358280
jpdict build --help
```

Use `--lemma` repeatedly for multiple candidates. The application can display `pairs` and `senses` directly without treating a flat list of meanings as interchangeable readings.

## Licensing and attribution

Original Ruby code is [MIT licensed](LICENSE.txt). Dictionary data is a separate work by **Fryderyk Mazurek**, licensed under [CC BY-NC-SA 4.0](https://github.com/dedyk/JaponskiSlownik/blob/6e73b0a6a5aec31d4d91d5808e84397a3f8c145c/LICENCE_japanese_polish_dictionary). Generated data retains that license; MIT licensing of this gem does not relicense the dictionary or remove its noncommercial and share-alike conditions.

The gem package contains no dictionary corpus or upstream Java code. Each generated database embeds the upstream license notice, attribution, pinned revision, source SHA-256, format version/date, build version, counts, and an explanation of the transformation. Preserve that information when distributing a database and display attribution in an integrating app. See [attribution](docs/ATTRIBUTION.md) for the upstream and underlying-data references.

## Development and validation

```sh
bundle exec rake test
```

Tests generate small original fixtures and use real SQLite databases; no upstream download or network access is required. They cover malformed CSV, nested quoting, sense/reading restrictions, kana normalization, lemmas, homographs, Polish diacritics, concurrent access, atomic replacement, provenance, and CLI behavior.

See [source format](docs/upstream-format.md) and [full-snapshot validation](docs/validation.md). Supporting EPUB import, sentence analysis, Japanese deinflection, or a reading UI belongs outside this first gem release.
