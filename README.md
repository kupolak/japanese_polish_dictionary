# japanese_polish_dictionary

Offline Japanese–Polish dictionary lookup for Ruby. Data comes from [dedyk/JaponskiSlownik](https://github.com/dedyk/JaponskiSlownik) and is built into a local SQLite file; the gem itself bundles no dictionary.

## Install

Released on [RubyGems](https://rubygems.org/gems/japanese_polish_dictionary). Ruby 3.3 or newer.

```sh
gem install japanese_polish_dictionary
```

## Get the dictionary

```sh
jpdict update --database dict.sqlite3
```

This downloads the newest upstream release (a `release_YYYYMMDD` tag, about 80 MB of CSV) and builds a database of about 220 MiB. Run it again to update; it does nothing when the database is current.

- `--release TAG` builds a specific release instead of the newest.
- A failed build keeps the old database. After a successful one, reopen any open handles.
- A `.lock` file stays next to the database.
- `jpdict info` shows the source release, license, and counts; `jpdict verify` checks integrity.

To build from a CSV you already have, use `jpdict build --source input/word2.csv --revision COMMIT_SHA --database dict.sqlite3`. It expects the upstream license file one directory above the CSV, or pass `--license FILE`.

## Use

```ruby
require "japanese_polish_dictionary"

JapanesePolishDictionary.open("dict.sqlite3") do |dictionary|
  match = dictionary.lookup("食べる", reading: "たべる").first
  match.id        # => 1358280, the upstream entry ID
  match.meanings  # => ["jeść", ...]
  match.pairs     # permitted written/reading pairs with their sense numbers
  match.senses    # applicable Polish senses with notes and labels
  match.to_h      # JSON-ready

  dictionary.lookup("食べた", lemmas: ["食べる"]) # lemmas come from your tokenizer
  dictionary.prefix("食べ", limit: 10)
  dictionary.search("jeść", limit: 10)
  dictionary.entry(1358280)
end

JapanesePolishDictionary.update(database: "dict.sqlite3")
```

The same from the command line, as JSON:

```sh
jpdict lookup --database dict.sqlite3 --reading たべる 食べる
jpdict lookup --database dict.sqlite3 --lemma 食べる 食べた
jpdict prefix --database dict.sqlite3 食べ
jpdict search --database dict.sqlite3 jeść
jpdict entry  --database dict.sqlite3 1358280
```

### Lookup rules

- Written forms are compared in Unicode NFC. Readings also fold katakana to hiragana. Romaji and half-width kana are not searched.
- `lookup` returns exact matches first, then lemma matches in the order given. The gem does no deinflection of its own.
- Japanese results are ordered by upstream priority tags, then entry ID.
- `search` matches whole Polish words in glosses, case-insensitively. All words must occur. Diacritics matter and there is no stemming.
- Queries are limited to 200 characters and results to 100. No match returns `[]`; an unknown entry ID returns `nil`.
- A handle is read-only and safe to share between threads. Open a new one after forking.

## License

The code is © 2026 JapanesePolishDictionary contributors under the [GNU GPL, version 3 or later](LICENSE.txt). The dictionary data is © Fryderyk Mazurek under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/): noncommercial and share-alike. The GPL does not cover it. Every built database embeds the upstream notice and its source revision.

An application using the data must show the author, the [source](https://github.com/dedyk/JaponskiSlownik), the license, and the source revision. Keep the embedded notice when sharing a database. Upstream builds on other resources, including [EDRDG](https://www.edrdg.org/edrdg/licence.html) dictionaries; see the author's [project information](https://www.japonski-pomocnik.pl/info).

## Development

`bundle exec rake` runs the tests and RuboCop; neither needs the network.

A daily workflow imports each new upstream release and records its commit in `UPSTREAM_REVISION`, so a format change upstream shows up as a failed run.
