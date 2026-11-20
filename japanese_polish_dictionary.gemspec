# frozen_string_literal: true

require_relative "lib/japanese_polish_dictionary/version"

Gem::Specification.new do |spec|
  spec.name = "japanese_polish_dictionary"
  spec.version = JapanesePolishDictionary::VERSION
  spec.authors = ["JapanesePolishDictionary contributors"]
  spec.summary = "Offline Japanese–Polish dictionary lookup for Ruby"
  spec.description = "Build and query an independent SQLite index from JaponskiSlownik human CSV data, preserving readings, senses, restrictions, and provenance."
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3"
  spec.files = Dir["lib/**/*.rb", "exe/*", "docs/**/*.md", "README.md", "LICENSE.txt"]
  spec.bindir = "exe"
  spec.executables = ["jpdict"]
  spec.require_paths = ["lib"]
  spec.metadata["rubygems_mfa_required"] = "true"
  spec.add_dependency "csv", ">= 3.3", "< 4"
  spec.add_dependency "sqlite3", ">= 2.8", "< 3"
end
