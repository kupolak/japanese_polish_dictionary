# japanese_polish_dictionary

Offline Japanese–Polish dictionary for the terminal and for Ruby, built from [dedyk/JaponskiSlownik](https://github.com/dedyk/JaponskiSlownik) into a local SQLite file.

## Install

Ruby 3.3 or newer.

```sh
gem install japanese_polish_dictionary
jpdict update
```

`jpdict update` downloads the dictionary (about 80 MB) and builds `~/.local/share/jpdict/dict.sqlite3` (about 260 MB). Run it again to update.

## Command line

```sh
jpdict 食べる    # Japanese: the exact word, or else words that start with it
jpdict jesc      # Polish: whole words, diacritics optional
jpdict taberu    # romaji, when no Polish word matches
```

A terminal shows one result at a time, with the keys on the last line. A pipe or `--json` gets JSON. `jpdict --help` lists the other commands.

## Ruby

```ruby
require "japanese_polish_dictionary"

JapanesePolishDictionary.update(database: "dict.sqlite3")

JapanesePolishDictionary.open("dict.sqlite3") do |dictionary|
  match = dictionary.lookup("食べる", reading: "たべる").first
  match.meanings  # => ["jeść", ...]
  match.to_h      # forms, senses, notes; JSON-ready

  dictionary.lookup("食べた", lemmas: ["食べる"]) # lemmas come from your tokenizer
  dictionary.prefix("食べ", limit: 10)
  dictionary.search("jeść", limit: 10)
  dictionary.romaji("taberu")
  dictionary.entry(1358280)                       # by upstream entry ID
end
```

- There is no deinflection and no stemming: pass lemmas yourself, and search Polish by whole words.
- Katakana and hiragana readings match each other. Polish matches the exact spelling first, then without diacritics.
- Romaji is matched as upstream spells it: Hepburn, long vowels as `ou` and `uu`.
- Queries are limited to 200 characters and results to 100.
- A handle is read-only and safe to share between threads. Open a new one after forking.

## License

The code is under the [GNU GPL, version 3 or later](LICENSE.txt).

The dictionary data is © Fryderyk Mazurek under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) (noncommercial, share-alike); the GPL does not cover it. An application using the data must show the author, the [source](https://github.com/dedyk/JaponskiSlownik), the license, and the source revision. Every built database embeds them: see `jpdict info`. Upstream builds on other resources, including [EDRDG](https://www.edrdg.org/edrdg/licence.html) dictionaries; see the author's [project information](https://www.japonski-pomocnik.pl/info).

## Development

`bundle exec rake` runs the tests and RuboCop. A daily workflow imports each new upstream release and records its commit in `UPSTREAM_REVISION`.
