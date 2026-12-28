module CrossReferences
  class NoteContext
    attr_reader :paragraphs, :suggestion

    def self.for(link)
      return unless link.evidences.any? { |e| e.active && !e.hidden && e.dataset == "ntbt" && e.origin == "STUDY_CITATION" }

      source = Passage.parse(link.source)
      return unless source

      html = Verse.joins(:translation, :book)
        .where(translations: { identifier: "spa-ntbt" }, books: { book_id: source.book_id },
          chapter: source.start_chapter, verse_number: source.start_verse).pick(:study_note_html)
      new(html, link.target) if html.present?
    end

    def initialize(html, target)
      @paragraphs = []
      titles = []
      heading = nil
      Nokogiri::HTML5.fragment(html).css("h1,h2,h3,h4,h5,h6,p,li").each do |node|
        if node.name.start_with?("h")
          heading = node.text.squish
        elsif matches?(node.text, target)
          @paragraphs << node.text.squish
          titles << heading if relevant?(heading, target)
        end
      end
      @paragraphs.uniq!
      @suggestion = titles.first if titles.uniq.one?
    end

    private

    def matches?(text, target)
      Extractor.each_citation(text) { |passage, _| return true if passage&.reference == target }
      false
    end

    # A section can also cite other books. Require a specific title naming this book.
    def relevant?(heading, target)
      return false unless heading.present? && heading.length <= 250

      book = Passage.normalize(Passage::NAMES.fetch("es").fetch(target.first(3)))
      title = Passage.normalize(heading)
      title != book && title.match?(/(?<![1-3] )\b#{Regexp.escape(book)}\b/) && !title.match?(Passage::CITATION)
    end
  end
end
