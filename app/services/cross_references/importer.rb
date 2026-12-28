module CrossReferences
  class Importer
    def call(path, dry_run: false)
      data = JSON.parse(File.read(path))
      books = data.fetch("libros")
      unless data.values_at("schema", "version", "idioma", "edicion") == [ 3, "NTBT", "es", "estudio" ] &&
          books.pluck("codigo").sort == Passage::CODES.sort
        raise ArgumentError, "Expected the complete NTBT study JSON (schema 3)"
      end

      translation = Translation.find_by!(identifier: "spa-ntbt")
      catalog = Catalog.new(translation)
      catalog.preload(Passage::CODES)
      extractor = Extractor.new(catalog)
      CrossReference.transaction do
        translation.lock! unless dry_run
        books.each do |book|
          code = book.fetch("codigo")
          validate_book!(translation, book)
          rows = extractor.book_rows(book)
          extractor.counts[:links] += rows.map { |source, target, _| [ source, target ] }.uniq.size
          persist(code, rows) unless dry_run
        end
      end
      extractor.counts
    end

    private

    def validate_book!(translation, book)
      expected = translation.verses.joins(:book).where(books: { book_id: book.fetch("codigo") })
        .order(:chapter, :verse_number).pluck(:chapter, :verse_number, :text)
      actual = book.fetch("capitulos").flat_map do |chapter|
        chapter.fetch("versiculos").map { |v| [ chapter.fetch("numero"), v.fetch("numero"), v.fetch("texto") ] }
      end
      raise ArgumentError, "Run ntbt:import with this edition first" if expected.empty? || actual != expected
    end

    def persist(code, rows)
      keys = rows.map { |source, target, _| { source: source, target: target } }.uniq
      keys.each_slice(1000) { |batch| CrossReference.insert_all(batch, unique_by: [ :source, :target ]) }
      ids = CrossReference.where("source = ? OR source LIKE ?", code, "#{code} %")
        .pluck(:source, :target, :id).to_h { |s, t, id| [ [ s, t ], id ] }
      current = CrossReferenceEvidence.where(dataset: "ntbt", cross_reference_id: ids.values, active: true)
        .pluck(:cross_reference_id, :origin, :id, :hint).to_h { |id, kind, pk, hint| [ [ id, kind ], [ pk, hint ] ] }
      additions = rows.filter_map do |source, target, origin, hint|
        id = ids.fetch([ source, target ])
        previous = current.delete([ id, origin ])
        next if previous && previous.last == hint

        { cross_reference_id: id, origin: origin, dataset: "ntbt", active: true, hint: hint }
      end
      additions.each_slice(1000) do |batch|
        CrossReferenceEvidence.upsert_all(batch, unique_by: :unique_reference_evidence, update_only: [ :active, :hint ])
      end
      CrossReferenceEvidence.where(id: current.values.map(&:first)).update_all(active: false)
    end
  end
end
