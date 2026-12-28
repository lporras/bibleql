module CrossReferences
  class Extractor
    attr_reader :counts

    def initialize(catalog)
      @catalog = catalog
      @counts = Hash.new(0)
    end

    def book_rows(book)
      @rows = {}
      code = book.fetch("codigo")
      extract(code, "BOOK_INTRO", text(book.fetch("intro")))
      book.fetch("capitulos").each do |chapter|
        key = "#{code} #{chapter.fetch("numero")}"
        extract(key, "CHAPTER_INTRO", text(chapter["intro"])) if chapter["intro"]
        chapter.fetch("versiculos").each do |verse|
          source = "#{key}:#{verse.fetch("numero")}"
          extract(source, "EDITORIAL", text(verse["referencias"])) if verse["referencias"]
          note = Nokogiri::HTML5.fragment(verse.fetch("nota"))
          origin = "STUDY_CITATION"
          note.children.each do |node|
            if node.name.match?(/\Ah[1-3]\z/)
              origin = Passage.normalize(node.text) == "relaciones biblicas" ? "STUDY_RELATION" : "STUDY_CITATION"
            end
            next unless node.text.include?(":")

            # Keep list items separate. Concatenation can hide a numbered book at the next boundary.
            items = node.css("li")
            if items.empty?
              extract(source, origin, node.text)
            else
              items.each { |item| extract(source, origin, item.text) }
            end
          end
        end
      end
      @rows.map { |key, hint| [ *key, hint ] }
    end

    def self.each_citation(prose)
      normalized = Passage.normalize(prose.tr("–—", "--"))
      normalized.scan(Passage::CITATION) do
        match = Regexp.last_match
        passage = Passage.from_match(match)
        yield passage, match.begin(0)
        next unless passage

        # Only expand contiguous comma-separated verse numbers after a full citation.
        offset = match.end(0)
        while (part = /\G,\s*(\d{1,3}(?:-\d{1,3})?)(?![\d:]|\s+\p{L}+\s+\d+:)/.match(normalized, offset))
          yield Passage.parse("#{passage.book_id} #{passage.end_chapter}:#{part[1]}"), offset
          offset = part.end(0)
        end
      end
    end

    private

    def text(html)
      Nokogiri::HTML5.fragment(html).children.map(&:text).join(" ")
    end

    def extract(source, origin, prose)
      self.class.each_citation(prose) do |passage, offset|
        hint = if origin == "STUDY_RELATION" && offset.zero?
          prose.squish.match(/\A.+?\d+:\d+(?:[-–—]\d+)?\s*:\s+(.{1,250})\z/)&.[](1)
        end
        record(source, origin, passage, hint)
      end
    end

    def record(source, origin, passage, hint = nil)
      unless @catalog.valid?(passage)
        @counts[:invalid] += 1
        return
      end
      target = passage.reference
      return if target == source

      key = [ source, target, origin ]
      @counts[origin] += 1 unless @rows.key?(key)
      @rows[key] ||= hint
    end
  end
end
