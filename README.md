# JapanesePolishDictionary

A standalone Ruby library for offline Japanese–Polish dictionary lookup using [dedyk/JaponskiSlownik](https://github.com/dedyk/JaponskiSlownik). The first release targets the upstream `input/word2.csv` human CSV format and builds a separate SQLite data file.

The library is independent of Hanami, Rails, PostgreSQL, and the Yomi application. Reader integration is a separate step.

## Licensing

Original Ruby code in this repository is MIT licensed. Dictionary data is not included in the gem. The upstream Polish dictionary is copyright Fryderyk Mazurek, licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). Preserve its attribution and license when using or distributing data. The upstream application code has a separate license; its Java implementation is not copied into this library.

## Development

```sh
bundle install
bundle exec rake test
```

The importer and lookup API are being implemented against a pinned upstream snapshot. Downloaded sources, generated dictionaries, and package artifacts are excluded from Git.
