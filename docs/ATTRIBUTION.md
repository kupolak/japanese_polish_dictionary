# Attribution and data licensing

The Ruby implementation in this project is original code licensed under MIT. No Java source from JaponskiSlownik is included or executed. The upstream application's source license is distinct from its dictionary data license.

Dictionary data comes from [JaponskiSlownik](https://github.com/dedyk/JaponskiSlownik), maintained by Fryderyk Mazurek for [Japoński Pomocnik](https://www.japonski-pomocnik.pl/). The tested source is commit `6e73b0a6a5aec31d4d91d5808e84397a3f8c145c`, `input/word2.csv`, format 1.10, dated 2026-11-20.

The upstream [dictionary notice](https://github.com/dedyk/JaponskiSlownik/blob/6e73b0a6a5aec31d4d91d5808e84397a3f8c145c/LICENCE_japanese_polish_dictionary) credits **Słownik japońsko-polski © Fryderyk Mazurek** and licenses it under [Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-nc-sa/4.0/). The importer embeds the supplied notice verbatim and stores its SHA-256 alongside the generated index's provenance. This data is not included in the gem distribution.

The upstream project also acknowledges underlying resources, including EDRDG dictionaries; see the author's [project information and attribution](https://www.japonski-pomocnik.pl/info) and the [EDRDG licence statement](https://www.edrdg.org/edrdg/licence.html). This importer preserves the Japanese forms, sense relationships, and neutral dictionary labels supplied by the upstream Polish dictionary. It excludes English glosses/notes, example-sentence collections, audio, and stroke-order assets. It does not imply endorsement by the upstream author or EDRDG.

The transformation consists of selecting Polish glosses/notes and related metadata, retaining source IDs and restrictions, and building SQLite lookup and reverse-search indexes. Generated database metadata explicitly identifies this transformation. Data updates require a new source revision and checksum; the gem never downloads updates automatically.

An integrating application should show the dictionary's author, source link, license link, and source revision, and retain the complete embedded notice and provenance when sharing the SQLite file. The MIT code license does not grant commercial rights to the separately licensed data.
