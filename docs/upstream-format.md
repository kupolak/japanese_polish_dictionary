# Supported upstream format

The importer targets released `input/word2.csv` human CSV version **1.10**, verified against [this upstream revision](https://github.com/dedyk/JaponskiSlownik/tree/6e73b0a6a5aec31d4d91d5808e84397a3f8c145c). Legacy `word01.csv`–`word04.csv` and editor/proposal exports are not accepted.

The outer file is UTF-8, comma-delimited CSV with 11 fields per nonblank record. Cells may contain quoted commas, quotes, and embedded newlines. A UTF-8 BOM is accepted. Wholly empty separator records are ignored. Column numbers below are zero-based; columns after the last documented field must be empty.

| Record | Fields after record type in column 0 |
| --- | --- |
| `HEADER` | 1: format version; 2: ISO source date |
| `BEGIN`, `END` | 1: positive source entry ID |
| `KANJI` | 1: ID; 2: text; 3: newline-separated information; 4: priorities |
| `READING` | 1: ID; 2: kana type; 3: kana; 4: romaji; 5: `-` or `NO_KANJI`; 6: written restrictions; 7: information; 8: priorities |
| `COMMON` | 1: ID; 2: nested loanword CSV |
| `INFO_POL`, `INFO_ENG` | 1: ID; 2: entry information as `text\|type` |
| `SENSE_COMMON` | 1: ID; 2: written restrictions; 3: reading restrictions; 4: parts of speech; 5: nested references; 6: fields; 7: information; 8: dialects |
| `SENSE_POL`, `SENSE_ENG` | 1: ID; 2: nested gloss CSV; 3: newline-separated sense notes |

Lists of forms, restrictions, labels, and notes use embedded newlines. They are not comma-separated lists. Original labels are retained rather than translated or mapped to a new enum.

Nested CSV uses `|` as the delimiter, standard quote escaping, and newline-separated records:

- Loanword records have four fields: type, wasei marker, language, text. `-` marks an absent value in the first three fields.
- References have seven fields: type, dictionary, entry ID, sense number, written form, reading, text. `-` marks an absent value. A legacy single-field reference is preserved as text.
- Glosses have one or two fields: text and optional gloss type. A quoted gloss may itself contain a pipe, quote, comma, or newline. Types such as `lit`, `fig`, and `expl` are preserved.

An entry starts at `BEGIN` and ends at `END` with the same ID. All internal records must have that ID. Each `SENSE_COMMON` starts a new numbered sense; subsequent language records belong to it. Language records cannot repeat within one sense. English records are validated but their glosses and notes are omitted from the indexed payload. Sense ordinals therefore remain aligned with the source rather than being renumbered after language selection.

The parser rejects unknown records, unsupported versions, malformed nested CSV, mismatched IDs, missing delimiters/required fields, invalid encoding, and restrictions referring to absent forms. The database enforces unique imported entry IDs. A build containing no Polish entries fails. The builder hashes the source before and after import and keeps the previous output on failure.

## SQLite contract

Application ID is `0x4A504450` (`JPDP`); schema version is 1. `entries` holds immutable JSON payloads keyed by source ID. `forms` indexes written NFC keys and kana-folded reading keys. The FTS5 `polish` table indexes Polish glosses using `unicode61 remove_diacritics 0`. `metadata` holds the JSON manifest, including the complete upstream license notice.

The reader opens SQLite read-only, checks the application/schema identifiers, and serializes access to its connection. `verify` runs SQLite integrity/foreign-key checks and compares entry/form/search-row counts with the manifest. It does not authenticate the upstream revision or compare every payload with the original CSV; the pinned source SHA-256 and a separate full-source comparison provide those checks.
