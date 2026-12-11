# frozen_string_literal: true

module JapanesePolishDictionary
  # A one-line progress bar redrawn in place, with a line kept for each finished step.
  # Anything but a terminal (a pipe, a log file) gets one plain line per step instead.
  class ProgressBar
    WIDTH = 30
    REDRAW = 0.05 # seconds between redraws

    def initialize(output, clock: -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }, color: !ENV.key?("NO_COLOR"))
      @output, @clock, @color = output, clock, color
      @terminal = output.respond_to?(:tty?) && output.tty?
    end

    # `fraction` is 0.0..1.0, or nil when the total is unknown; `detail` is shown after the bar.
    def update(label, fraction, detail)
      start(label) unless label == @label
      @fraction, @detail = fraction, detail
      now = @clock.call
      return if !@terminal || (@drawn && now - @drawn < REDRAW)

      @drawn = now
      draw(paint(label, 36), "#{detail}  #{remaining(now)}".rstrip)
    end

    # Ends the current step: its line stays on the screen with the time it took.
    def finish(done: true)
      return unless @label

      if @terminal
        @fraction = 1.0 if done && @fraction
        draw(paint(@label, done ? 32 : 31), "#{@detail}  #{clock(@clock.call - @started)}")
        @output.puts
      end
      @label = nil
    end

    private

    def start(label)
      finish
      @label, @started, @drawn, @fraction, @detail = label, @clock.call, nil, nil, nil
      @output.puts("#{label}...") unless @terminal
    end

    def draw(label, text)
      filled = @fraction ? (@fraction.clamp(0.0, 1.0) * WIDTH).floor : 0
      bar = paint("━" * filled, 32) + paint("━" * (WIDTH - filled), 90)
      percent = @fraction ? format("%3d%%", (@fraction.clamp(0.0, 1.0) * 100).floor) : "    "
      @output.print("\r\e[2K#{label}  #{bar} #{percent}  #{text}")
    end

    def remaining(now)
      return "" unless @fraction && @fraction > 0.02 && @fraction < 1

      "#{clock((now - @started) * (1 - @fraction) / @fraction)} left"
    end

    def clock(seconds) = seconds.round.divmod(60).then { |minutes, rest| "#{minutes}:#{rest.to_s.rjust(2, '0')}" }

    def paint(text, code) = @color ? "\e[#{code}m#{text}\e[0m" : text
  end
end
