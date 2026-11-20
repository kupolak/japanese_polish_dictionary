# frozen_string_literal: true

module JapanesePolishDictionary
  class Error < StandardError; end
  class FormatError < Error; end
  class BuildError < Error; end
  class DatabaseError < Error; end
  class ClosedError < Error; end
end
