# frozen_string_literal: true

require_relative "lib/japanese_polish_dictionary/version"

Gem::Specification.new do |spec|
  spec.name = "japanese_polish_dictionary"
  spec.version = JapanesePolishDictionary::VERSION
  spec.authors = ["JapanesePolishDictionary contributors"]
  spec.summary = "Offline Japanese–Polish dictionary lookup for Ruby"
  spec.description = "Build, update, and query an SQLite index of JaponskiSlownik data, preserving readings, senses, restrictions, and provenance."
  spec.homepage = "https://github.com/kupolak/japanese_polish_dictionary"
  spec.license = "GPL-3.0-or-later"
  spec.required_ruby_version = ">= 3.3"
  spec.files = Dir["lib/**/*.rb", "exe/*", "README.md", "CHANGELOG.md", "LICENSE.txt"]
  spec.bindir = "exe"
  spec.executables = ["jpdict"]
  spec.require_paths = ["lib"]
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"
  spec.add_dependency "csv", ">= 3.3", "< 4"
  spec.add_dependency "sqlite3", ">= 2.8", "< 3"
end
