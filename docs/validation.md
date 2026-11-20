# Version 0.1.0 validation

Validated locally on macOS arm64, Ruby 3.3.6, SQLite3 gem 2.9.0, and CSV gem 3.3.7. CI is configured for Ruby 3.3 and 3.4 on Linux; that hosted workflow has not been run as part of the local validation.

## Full-source build

Source: `dedyk/JaponskiSlownik`, commit `6e73b0a6a5aec31d4d91d5808e84397a3f8c145c`, `input/word2.csv`, format 1.10, source date 2026-11-20. The full commit ID was recorded from the GitHub source archive's revision comment.

Source SHA-256:

```text
765bf26dc55f064398ce1d41953f19829c41a3391946820c95411a02770d11aa
```

Upstream dictionary license-notice SHA-256:

```text
f3ba393becb115a085bd74a7fcb044be1af174573d818e653f147ba0e9920d1f
```

| Item | Count |
| --- | ---: |
| Source/imported entries | 178,932 |
| Skipped entries | 0 |
| Senses with Polish glosses | 214,010 |
| Polish glosses | 413,693 |
| Indexed written/reading forms | 416,095 |

The generated database is approximately 219 MiB. SQLite `integrity_check` returned `ok`; foreign-key and manifest-count checks passed.

An independent Python implementation using Python's standard CSV and SQLite libraries read the entire source and compared **every entry payload, field by field**, with the generated database. All 178,932 entries matched, including forms, readings, restrictions, gloss types, notes, usage labels, loanwords, and references. This comparison was separate from the Ruby importer; the local report is in ignored `tmp/validation-report.json`.

## Lookup checks

Real-source lookups were checked for `猫`, `食べる`, `今日`, `上手`, and `橋`; the separate source IDs/readings remained distinct. `食べた` with lemma `食べる` and surface reading `たべた` returned source entry 1358280 as a lemma match. Reverse search for `jeść` returned Polish gloss matches.

One warm local run of 1,000 repeated `lookup("食べる", reading: "たべる")` calls took approximately 0.080 seconds on this machine. This is a single repeated-query check, not a representative workload or latency guarantee.

The automated suite passed **18 tests and 127 assertions, with no failures, errors, or skips**. It uses original synthetic fixtures and real temporary SQLite databases. It exercises malformed sources, nested CSV, restricted senses/readings, homographs, NFC/kana normalization, exact/lemma/prefix/Polish search, immutable results, read-only connections, thread sharing, CLI execution, provenance, duplicate imported IDs, atomic replacement, and rejection of source changes during a build. Reproduce it with `bundle exec rake test`.

The release package was built locally and installed into an isolated temporary gem directory. Its generated `jpdict` executable ran from outside the repository and successfully queried the real SQLite database for `食べる`, returning entry 1358280 and `jeść`. Package contents were inspected: corpus files, generated SQLite databases, and downloaded Java sources are excluded. Packaging does not publish the gem or dictionary.
