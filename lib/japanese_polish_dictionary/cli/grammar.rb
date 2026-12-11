# frozen_string_literal: true

module JapanesePolishDictionary
  # Polish names for the upstream (JMdict) part-of-speech labels. An unknown label is shown as it is.
  module Grammar
    LABELS = {
      "noun (common) (futsuumeishi)" => "rzeczownik",
      "noun or participle which takes the aux. verb suru" => "rzeczownik + suru",
      "nouns which may take the genitive case particle 'no'" => "rzeczownik + no",
      "noun or verb acting prenominally" => "określenie przed rzeczownikiem",
      "noun, used as a suffix" => "rzeczownik jako przyrostek",
      "noun, used as a prefix" => "rzeczownik jako przedrostek",
      "transitive verb" => "czasownik przechodni",
      "intransitive verb" => "czasownik nieprzechodni",
      "auxiliary verb" => "czasownik posiłkowy",
      "verb unspecified" => "czasownik",
      "Ichidan verb" => "czasownik ichidan",
      "Ichidan verb - zuru verb (alternative form of -jiru verbs)" => "czasownik ichidan (-zuru)",
      "Ichidan verb - kureru special class" => "czasownik ichidan (kureru)",
      "Godan verb - Iku/Yuku special class" => "czasownik godan (iku/yuku)",
      "Godan verb - -aru special class" => "czasownik godan (-aru)",
      "suru verb - included" => "czasownik suru",
      "suru verb - special class" => "czasownik suru, klasa specjalna",
      "su verb - precursor to the modern suru" => "czasownik su (dawne suru)",
      "Kuru verb - special class" => "czasownik kuru",
      "irregular nu verb" => "czasownik nieregularny nu",
      "irregular ru verb, plain form ends with -ri" => "czasownik nieregularny ru (-ri)",
      "adjective (keiyoushi)" => "i-przymiotnik",
      "adjective (keiyoushi) - yoi/ii class" => "i-przymiotnik (yoi/ii)",
      "adjectival nouns or quasi-adjectives (keiyodoshi)" => "na-przymiotnik",
      "archaic/formal form of na-adjective" => "na-przymiotnik, forma archaiczna lub formalna",
      "pre-noun adjectival (rentaishi)" => "przydawka (rentaishi)",
      "auxiliary adjective" => "przymiotnik posiłkowy",
      "'taru' adjective" => "przymiotnik taru",
      "'ku' adjective (archaic)" => "przymiotnik ku, archaiczny",
      "'shiku' adjective (archaic)" => "przymiotnik shiku, archaiczny",
      "adverb (fukushi)" => "przysłówek",
      "adverb taking the 'to' particle" => "przysłówek + to",
      "expressions (phrases, clauses, etc.)" => "wyrażenie",
      "interjection (kandoushi)" => "wykrzyknik",
      "suffix" => "przyrostek",
      "prefix" => "przedrostek",
      "particle" => "partykuła",
      "pronoun" => "zaimek",
      "counter" => "klasyfikator",
      "conjunction" => "spójnik",
      "numeric" => "liczebnik",
      "auxiliary" => "słowo posiłkowe",
      "copula" => "łącznik (kopuła)",
      "unclassified" => "niesklasyfikowane"
    }.freeze
    # "Nidan verb (lower class) with 'mu' ending (archaic)" and the like.
    CONJUGATION = /\A(Godan|Yodan|Nidan) verb(?: \((lower|upper) class\))? with '(.+?)' ending(.*)\z/
    CLASSES = { "lower" => " dolny", "upper" => " górny" }.freeze
    TRAITS = { "archaic" => "archaiczny", "irregular" => "nieregularny", "special class" => "klasa specjalna" }.freeze

    def self.polish(label)
      LABELS.fetch(label) do
        next label unless (match = CONJUGATION.match(label))

        traits = TRAITS.filter_map { |english, polish| polish if match[4].include?(english) }
        ["czasownik #{match[1].downcase}#{CLASSES[match[2]]} (-#{match[3]})", *traits].join(", ")
      end
    end
  end
end
