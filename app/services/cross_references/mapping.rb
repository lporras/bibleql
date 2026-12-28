module CrossReferences
  # Exact, reviewed exceptions, including ranges. A missing equivalent is nil.
  class Mapping
    RULES = YAML.load_file(Rails.root.join("config/cross_reference_mappings.yml")).freeze

    def initialize(translation)
      @rules = RULES.fetch(translation.identifier, {})
    end

    def local(key)
      @rules.fetch(key, key)
    end

    def scope(book, chapter, verse, include_book:)
      base = CrossReference.from_context(book, chapter, verse, include_book: include_book)
      return base if @rules.empty?

      matches = @rules.filter_map do |canonical, mapped|
        next if mapped.nil?
        if mapped == book && (include_book || !chapter) ||
            chapter && mapped == "#{book} #{chapter}" ||
            chapter && (verse ? mapped == "#{book} #{chapter}:#{verse}" : mapped.start_with?("#{book} #{chapter}:"))
          canonical
        end
      end
      base.where.not(source: @rules.keys).or(CrossReference.where(source: matches))
    end
  end
end
