# frozen_string_literal: true

module CrossReferences
  # Canonical keys use USFM book IDs, independently of the selected edition.
  class Passage < Data.define(:book_id, :start_chapter, :start_verse, :end_chapter, :end_verse)
    CODES = BibleImporter::CANONICAL_BOOK_IDS
    catalog = YAML.safe_load_file(Rails.root.join("config/cross_reference_books.yml"))
    NAMES = catalog.fetch("names").freeze

    def self.normalize(text)
      ActiveSupport::Inflector.transliterate(text).downcase.squish
    end

    ALIASES = NAMES.values.flat_map(&:to_a).to_h { |code, name| [ normalize(name), code ] }
      .merge(CODES.index_by(&:downcase))
      .merge(catalog.fetch("aliases")).freeze

    NUMBERS = /(\d{1,3})\s*:\s*(\d{1,3})(?:\s*[-–—]\s*(?:(\d{1,3})\s*:\s*)?(\d{1,3}))?/
    CITATION = /(?<![\p{L}\d])(#{Regexp.union(ALIASES.keys)})\.?\s+#{NUMBERS}(?![\p{L}\d]|\s*[-–—:]\s*\d)/i

    def self.parse(value)
      text = normalize(value.to_s.tr("–—", "--"))
      match = /\A#{CITATION}\z/.match(text)
      return from_match(match) if match

      # Keep the same English fallback as PassageLookup for complete typed references.
      # Do not rely on fuzzy parsing when extracting links from commentary.
      typed = /\A[1-3]?\s*[a-z. ]{2,32}\s+(#{NUMBERS})\z/.match(text)
      return unless typed

      ref = BibleRef::Reference.new(text)
      return unless ref.valid? && ref.ranges.one?

      first, last = ref.ranges.first
      return unless CODES.include?(first[:book]) && first[:book] == last[:book]

      from_match(/\A#{CITATION}\z/.match("#{first[:book]} #{typed[1]}"))
    end

    def self.from_match(match)
      name, chapter, verse, last_chapter, last_verse = match.captures
      start = [ chapter.to_i, verse.to_i ]
      finish = [ (last_chapter || chapter).to_i, (last_verse || verse).to_i ]
      return if start.include?(0) || finish.include?(0) || (start <=> finish).positive?

      new(ALIASES.fetch(name.downcase), *start, *finish)
    end

    def reference(locale = nil)
      name = locale ? NAMES.fetch(locale).fetch(book_id) : book_id
      text = "#{name} #{start_chapter}:#{start_verse}"
      return text if start_chapter == end_chapter && start_verse == end_verse

      suffix = start_chapter == end_chapter ? end_verse : "#{end_chapter}:#{end_verse}"
      "#{text}#{locale ? '–' : '-'}#{suffix}"
    end

    def order
      [ CODES.index(book_id), start_chapter, start_verse, end_chapter, end_verse ]
    end
  end
end
