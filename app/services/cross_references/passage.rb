# frozen_string_literal: true

module CrossReferences
  # Canonical keys use USFM book IDs, independently of the selected edition.
  class Passage < Data.define(:book_id, :start_chapter, :start_verse, :end_chapter, :end_verse)
    CODES = BibleImporter::CANONICAL_BOOK_IDS
    NAMES = {
      "es" => CODES.zip([
        "Génesis", "Éxodo", "Levítico", "Números", "Deuteronomio", "Josué", "Jueces", "Rut",
        "1 Samuel", "2 Samuel", "1 Reyes", "2 Reyes", "1 Crónicas", "2 Crónicas", "Esdras", "Nehemías",
        "Ester", "Job", "Salmos", "Proverbios", "Eclesiastés", "Cantares", "Isaías", "Jeremías",
        "Lamentaciones", "Ezequiel", "Daniel", "Oseas", "Joel", "Amós", "Abdías", "Jonás", "Miqueas",
        "Nahúm", "Habacuc", "Sofonías", "Hageo", "Zacarías", "Malaquías", "Mateo", "Marcos", "Lucas",
        "Juan", "Hechos", "Romanos", "1 Corintios", "2 Corintios", "Gálatas", "Efesios", "Filipenses",
        "Colosenses", "1 Tesalonicenses", "2 Tesalonicenses", "1 Timoteo", "2 Timoteo", "Tito", "Filemón",
        "Hebreos", "Santiago", "1 Pedro", "2 Pedro", "1 Juan", "2 Juan", "3 Juan", "Judas", "Apocalipsis"
      ]).to_h,
      "en" => CODES.zip([
        "Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy", "Joshua", "Judges", "Ruth",
        "1 Samuel", "2 Samuel", "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles", "Ezra", "Nehemiah",
        "Esther", "Job", "Psalms", "Proverbs", "Ecclesiastes", "Song of Songs", "Isaiah", "Jeremiah",
        "Lamentations", "Ezekiel", "Daniel", "Hosea", "Joel", "Amos", "Obadiah", "Jonah", "Micah",
        "Nahum", "Habakkuk", "Zephaniah", "Haggai", "Zechariah", "Malachi", "Matthew", "Mark", "Luke",
        "John", "Acts", "Romans", "1 Corinthians", "2 Corinthians", "Galatians", "Ephesians", "Philippians",
        "Colossians", "1 Thessalonians", "2 Thessalonians", "1 Timothy", "2 Timothy", "Titus", "Philemon",
        "Hebrews", "James", "1 Peter", "2 Peter", "1 John", "2 John", "3 John", "Jude", "Revelation"
      ]).to_h
    }.freeze

    def self.normalize(text)
      ActiveSupport::Inflector.transliterate(text).downcase.squish
    end

    ALIASES = NAMES.values.flat_map(&:to_a).to_h { |code, name| [ normalize(name), code ] }
      .merge(CODES.index_by(&:downcase))
      .merge("salmo" => "PSA", "psalm" => "PSA", "jn" => "JHN", "mt" => "MAT", "lc" => "LUK",
        "mc" => "MRK", "sal" => "PSA", "hechos de los apostoles" => "ACT", "cantar de los cantares" => "SNG").freeze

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
