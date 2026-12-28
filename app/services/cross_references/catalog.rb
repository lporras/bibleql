module CrossReferences
  # Validate coordinates against actual verse numbers, including gaps.
  class Catalog
    def initialize(translation)
      @translation = translation
      @numbers = {}
    end

    def preload(codes)
      missing = codes.uniq - @numbers.keys
      return if missing.empty?

      missing.each { |code| @numbers[code] = {} }
      @translation.verses.joins(:book).where(books: { book_id: missing })
        .pluck("books.book_id", :chapter, :verse_number).each do |book, chapter, verse|
          (@numbers[book][chapter] ||= Set.new) << verse
        end
    end

    def source?(code, chapter = nil, verse = nil)
      preload([ code ])
      chapters = @numbers.fetch(code)
      return chapters.any? unless chapter
      return chapters.key?(chapter) unless verse

      chapters[chapter]&.include?(verse)
    end

    def valid?(passage)
      return false unless passage

      preload([ passage.book_id ])
      chapters = @numbers.fetch(passage.book_id)
      (passage.start_chapter..passage.end_chapter).all? do |chapter|
        numbers = chapters[chapter]
        next false unless numbers

        first = chapter == passage.start_chapter ? passage.start_verse : 1
        last = chapter == passage.end_chapter ? passage.end_verse : numbers.max
        first <= last && (first..last).all? { |n| numbers.include?(n) }
      end
    end
  end
end
