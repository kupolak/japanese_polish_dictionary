# Changelog

## 0.2.0

- `jpdict update` and `jpdict build` draw a progress bar in a terminal, with the time left; elsewhere they print one line per step in place of a line every 5,000 entries.
- `search` also matches without Polish diacritics, after the exact spelling: `jesc` finds `jeść`. This and romaji change the database schema; run `jpdict update` once to rebuild an older database.
- `jpdict WORD` (or `jpdict find WORD`) looks a word up without naming a command: Japanese exactly and then by prefix, anything else in Polish and then as romaji.
- `jpdict romaji` and `Dictionary#romaji` find entries by the romaji of a reading.
- `lookup`, `prefix` and `search` show a card in a terminal (forms, romaji, senses with grammar, labels, notes and references), one match at a time: ← and → turn the results, ↑ and ↓ scroll, `/` asks for another word, `q` quits. Grammar labels are in Polish. A pipe or `--json` gets JSON as before.
- `--database` is optional and defaults to `~/.local/share/jpdict/dict.sqlite3`. Without a dictionary there, the error says to run `jpdict update`.
- `jpdict remove` and `JapanesePolishDictionary.remove` delete a dictionary database and its lock file.
- `JapanesePolishDictionary.update` takes `download_progress:`, called with `file:`, `bytes:` and `total:`. The `progress:` counts gain `:fraction`, the share of the source read.
- A custom `fetch:` is now called with the URL and a hash of open-uri options.

## 0.1.0

- Build an SQLite dictionary from `input/word2.csv`, with exact, lemma, prefix, and Polish lookup.
- `jpdict update` and `JapanesePolishDictionary.update` download the newest upstream release and rebuild the database when it changed. `--release TAG` picks a specific release.
