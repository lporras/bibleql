# frozen_string_literal: true

require "tmpdir"

class NtbtImporter
  STUDY_URL = "https://cdn.bibliatodo.com/ntbt/estudio/NTBT-json.zip"
  IDENTIFIER = "spa-ntbt"

  def import_latest!
    Dir.mktmpdir("ntbt-") do |dir|
      archive = File.join(dir, "study.zip")
      path = File.join(dir, "NTBT.json")
      system("curl", "--fail", "--silent", "--show-error", "--location", "--proto", "=https",
        "--max-time", "300", "--output", archive, STUDY_URL, exception: true)
      system("unzip", "-p", archive, "NTBT.json", out: path, exception: true)
      import!(path)
    end
  end

  def import!(path)
    data = JSON.parse(File.read(path))
    unless data.slice("schema", "version", "edicion", "idioma") ==
        { "schema" => 3, "version" => "NTBT", "edicion" => "estudio", "idioma" => "es" }
      raise ArgumentError, "Expected NTBT Spanish study JSON (schema 3)"
    end

    books = data.fetch("libros")
    unless books.map { |book| book.fetch("codigo") }.sort == BibleImporter::CANONICAL_BOOK_IDS.sort
      raise ArgumentError, "Expected the 66 canonical books"
    end

    Translation.transaction do
      translation = Translation.find_or_initialize_by(identifier: IDENTIFIER)
      translation.update!(
        name: "Nueva Traducción BibliaTodo", abbrev: "NTBT", language: "spa", language_name: "Spanish",
        note: "BibliaTodo Bible Society https://www.bibliatodo.org/es/ntbt/ | Licencia https://www.bibliatodo.org/es/license"
      )
      records = Book.all.index_by(&:book_id)
      books.sum do |book|
        record = records.fetch(book.fetch("codigo"))
        import_book(translation, record, book)
      end
    end
  end

  private

  def import_book(translation, record, book)
    name = translation.book_names.find_or_initialize_by(book: record)
    name.update!(name: book.fetch("nombre"), introduction_html: book.fetch("intro"))
    rows = book.fetch("capitulos").flat_map do |chapter|
      chapter.fetch("versiculos").map do |verse|
        {
          translation_id: translation.id, book_id: record.id, chapter: chapter.fetch("numero"),
          verse_number: verse.fetch("numero"), text: verse.fetch("texto"), study_note_html: verse.fetch("nota")
        }
      end
    end
    raise ArgumentError, "Empty book" if rows.empty?

    Verse.upsert_all(rows, unique_by: :index_verses_uniqueness)
    rows.size
  end
end
