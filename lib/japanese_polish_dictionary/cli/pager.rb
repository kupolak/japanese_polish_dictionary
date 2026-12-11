# frozen_string_literal: true

require "io/console"

module JapanesePolishDictionary
  # Shows one page at a time on the terminal's alternate screen. ← and → (or h and l, space, Enter) turn the
  # pages, ↑ and ↓ (or k and j) scroll a page longer than the screen, / asks for another word, and q, Esc or
  # Ctrl-C leave. `call` returns the page that was open, for the caller to print.
  class Pager
    STEPS = { "\e[C" => 1, "l" => 1, " " => 1, "\r" => 1, "\e[D" => -1, "h" => -1 }.freeze
    SCROLL = { "\e[B" => 1, "j" => 1, "\e[A" => -1, "k" => -1 }.freeze
    QUIT = ["q", "\e", "\u0003"].freeze
    HELP = "← → results   ↑ ↓ scroll   / search   q quit"

    # `search` takes a word and returns its pages, at least one.
    def initialize(pages, search:, input:, output:, color: false)
      @pages, @search, @input, @output, @color = pages, search, input, output, color
    end

    def call
      index = top = 0
      raw do
        @output.print("\e[?1049h")
        loop do
          top = draw(index, top)
          key = read_key
          break if key.nil? || QUIT.include?(key)

          index, top = key == "/" ? search(index, top) : move(key, index, top)
        end
      ensure
        @output.print("\e[?1049l")
      end
      @pages[index]
    end

    private

    # Raw mode delivers each key at once and unechoed; it also stops translating "\n", hence the "\r\n" in draw.
    def raw(&) = @input.respond_to?(:raw) ? @input.raw(&) : yield

    # The help line sits on the last row of the screen; where the size is unknown it follows the page.
    # Returns the scroll position that fits. ponytail: a wrapped line counts as one row.
    def draw(index, top)
      @rows = (@output.winsize.first if @output.respond_to?(:winsize)).to_i
      lines = @pages[index].lines
      help = "#{index + 1}/#{@pages.length}   #{HELP}"
      help = "\e[7m #{help} \e[0m" if @color
      top = @rows > 2 ? top.clamp(0, [lines.length - (@rows - 2), 0].max) : 0
      text = @rows > 2 ? "#{lines[top, @rows - 2].join}\e[#{@rows};1H#{help}" : "#{lines.join}\n\n#{help}"
      @output.print("\e[H\e[2J#{text.gsub("\n", "\r\n")}")
      top
    end

    def move(key, index, top)
      turned = (index + STEPS.fetch(key, 0)).clamp(0, @pages.length - 1)
      turned == index ? [index, top + SCROLL.fetch(key, 0)] : [turned, 0]
    end

    # The word is typed in the terminal's own line mode, which echoes it and handles Backspace and any script.
    def search(index, top)
      @output.print(@rows > 2 ? "\e[#{@rows};1H\e[2K/" : "\r\n/")
      word = (@input.respond_to?(:cooked) ? @input.cooked { @input.gets } : @input.gets).to_s.strip
      return [index, top] if word.empty?

      @pages = @search.call(word)
      [0, 0]
    rescue Interrupt
      [index, top]
    end

    # An arrow is Esc and two more bytes, which follow at once; Esc alone is a key of its own.
    def read_key
      key = @input.readpartial(1)
      return key unless key == "\e" && (!@input.respond_to?(:wait_readable) || @input.wait_readable(0.05))

      rest = @input.read_nonblock(2, exception: false)
      rest.is_a?(String) ? key + rest : key
    rescue EOFError
      nil
    end
  end
end
