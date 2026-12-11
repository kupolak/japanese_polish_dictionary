# frozen_string_literal: true

module JapanesePolishDictionary
  # One match as text for a terminal: its forms, romaji and whether it is common, then every sense with its
  # grammar, labels, notes and references, then the notes and loanword sources of the entry.
  module Card
    # SGR codes; the 16 basic colours follow the theme of the terminal.
    COLORS = { forms: "1;33", romaji: 36, common: 32, number: 1, grammar: 35, labels: 33, note: 2, reference: 36 }.freeze

    module_function

    def render(match, color:)
      paint = ->(text, part) { color ? "\e[#{COLORS.fetch(part)}m#{text}\e[0m" : text }
      about = about(match).map { |word| paint[word, word == "common" ? :common : :romaji] }.join(" · ")
      lines = [paint[forms(match), :forms]]
      lines << about unless about.empty?
      lines << ""
      grammar = nil
      match.senses.each do |sense|
        lines << "#{paint["#{sense[:number]}.", :number]} #{sense[:glosses].map { |gloss| gloss[:text] }.join('; ')}"
        # Grammar is shown once for a run of senses that share it.
        shown = sense[:parts_of_speech] == grammar ? [] : sense[:parts_of_speech].map { |label| Grammar.polish(label) }
        grammar = sense[:parts_of_speech]
        details = { grammar: shown, labels: sense[:fields] + sense[:dialects] + sense[:information] }.reject { |_, words| words.empty? }
        lines.concat(details.map { |part, words| "   #{paint[words.join(', '), part]}" })
        lines.concat(sense[:notes].map { |note| "   #{paint[note, :note]}" })
        references = sense[:references].filter_map { |reference| reference[:text] }
        lines << "   #{paint["→ #{references.join(', ')}", :reference]}" unless references.empty?
      end
      lines.push("", *extra(match.entry).map { |text| paint[text, :note] }) unless extra(match.entry).empty?
      lines.join("\n")
    end

    def forms(match)
      match.pairs.map { |pair| pair[:written] ? "#{pair[:written]}【#{pair[:reading]}】" : pair[:reading] }.uniq.join(", ")
    end

    def about(match)
      entry = match.entry
      spoken = match.pairs.map { |pair| pair[:reading] }
      about = entry.readings.select { |reading| spoken.include?(reading[:text]) }.filter_map { |reading| reading[:romaji] }.uniq
      about << "common" if (entry.written_forms + entry.readings).any? { |form| !form[:priorities].empty? }
      about
    end

    def extra(entry)
      entry.notes.map { |note| note[:text] } + entry.loanwords.map { |word| "from #{[word[:language], word[:text]].compact.join(': ')}" }
    end
  end
end
