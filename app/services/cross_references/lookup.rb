module CrossReferences
  class Lookup
    PRIORITY = %w[MANUAL EDITORIAL STUDY_RELATION STUDY_CITATION CHAPTER_INTRO BOOK_INTRO].freeze

    def initialize(translation, offline: false)
      @datasets = CrossReferenceEvidence.datasets(translation, offline: offline)
      @ntbt = translation.identifier == "spa-ntbt"
      @catalog = Catalog.new(translation)
      @mapping = Mapping.new(translation)
    end

    def call(book:, chapter: nil, verse: nil, include_book_introduction: false, locale: "es")
      return [] if @datasets.empty?
      raise ArgumentError, "A verse requires a chapter" if verse && !chapter
      raise ArgumentError, "Unknown source passage" unless @catalog.source?(book, chapter, verse)

      scope = @mapping.scope(book, chapter, verse, include_book: include_book_introduction)
      current = "#{book} #{chapter}:#{verse}"
      rows = entries(scope).reject { |row| verse && row[:excluded].include?(current) }.group_by { |row| row[:target] }
      rows.map do |target, group|
        group.sort_by! { |row| [ PRIORITY.index(row[:origin]), row[:source] ] }
        { target: target, reference: target.reference(locale), category: group.first[:category],
          origins: group.pluck(:origin).uniq, help_text: group.filter_map { |row| row[locale] }.first }
      end.sort_by { |row| [ PRIORITY.index(row[:origins].first), row[:target].order ] }
    end

    def each_export_batch
      return if @datasets.empty?

      Passage::CODES.each do |code|
        scope = CrossReference.where("source = ? OR source LIKE ?", code, "#{code} %")
        rows = entries(scope).map do |row|
          [ row[:source], row[:target].reference, row[:origin], row[:category], row["es"], row["en"], row[:excluded].to_json ]
        end
        yield rows if rows.any?
      end
    end

    private

    def entries(scope)
      records = scope.joins(:evidences).where(hidden: false,
        cross_reference_evidences: { dataset: @datasets, active: true, hidden: false })
        .order(:source, :target, "cross_reference_evidences.origin")
        .pluck(:id, :source, :target, :category, :excluded_sources, "cross_reference_evidences.origin", "cross_reference_evidences.hint",
          "cross_reference_evidences.dataset")
      return [] if records.empty?

      captions = CrossReferenceLabel.where(approved: true, cross_reference_id: records.map(&:first).uniq)
      labels = captions.pluck(:cross_reference_id, :locale, :description, :ntbt_only).group_by(&:first)
      @catalog.preload(records.flat_map { |_, source, target| [ @mapping.local(source)&.first(3), @mapping.local(target)&.first(3) ] }.compact.uniq)
      records.filter_map do |id, source, key, category, excluded, origin, hint, dataset|
        source = @mapping.local(source)
        key = @mapping.local(key)
        next unless source && key && source != key

        code, chapter, verse = source.split(/[ :]/)
        next unless @catalog.source?(code, chapter&.to_i, verse&.to_i)

        target = Passage.parse(key)
        next unless @catalog.valid?(target)

        result = { source: source, target: target, origin: origin, category: category, excluded: excluded }
        result["es"] = hint if @ntbt
        labels[id]&.each do |_, locale, text, restricted|
          next if restricted && (!@ntbt || dataset != "ntbt")

          result[locale] = text
        end
        result
      end
    end
  end
end
