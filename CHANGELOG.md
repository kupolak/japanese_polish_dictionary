# Changelog

## 0.1.0

- Build an SQLite dictionary from `input/word2.csv`, with exact, lemma, prefix, and Polish lookup.
- `jpdict update` and `JapanesePolishDictionary.update` download the newest upstream release and rebuild the database when it changed. `--release TAG` picks a specific release.
