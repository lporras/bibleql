# frozen_string_literal: true

require "sqlite3"

module OfflinePackages
  # Writes one translation to a standalone SQLite file following schema_v1.sql.
  #
  # verses.id is assigned in canonical order (book position, chapter, verse), so
  # clients get the exhaustive canonical concordance ordering with a plain ORDER BY id.
  class Builder
    SCHEMA_VERSION = 1
    APPLICATION_ID = 0x42514C31
    SCHEMA_SQL = Rails.root.join("app/services/offline_packages/schema_v1.sql").read.freeze
    REFERENCE_SQL = Rails.root.join("app/services/offline_packages/cross_references.sql").read.freeze
    STUDY_SQL = Rails.root.join("app/services/offline_packages/study.sql").read.freeze

    attr_reader :translation

    def initialize(translation)
      unless translation.offline_downloadable?
        raise NotDownloadable, "#{translation.identifier} is not flagged offline_downloadable"
      end

      @translation = translation
    end

    # Writes an uncompressed SQLite file to `path` (replacing any file there).
    # Returns the source digest.
    def build(path)
      FileUtils.rm_f(path)
      db = SQLite3::Database.new(path.to_s)
      db.execute_batch(SCHEMA_SQL)
      db.execute_batch(STUDY_SQL) if study?

      db.transaction do
        insert_books(db)
        insert_verses(db)
        insert_meta(db)
      end

      db.execute("INSERT INTO verses_fts(verses_fts) VALUES('rebuild')")
      db.execute("PRAGMA journal_mode = DELETE")
      db.execute("VACUUM")
      source_digest
    ensure
      db&.close
    end

    # Digest of the data (not the file bytes), so an unchanged translation can skip
    # re-uploading. Covers everything written except exported_at. Fed one book at a
    # time so the whole Bible is never held in memory as one string.
    def source_digest
      @source_digest ||= digest_content
    end

    def verse_count
      @verse_count ||= translation.verses.count
    end

    private

    def digest_content(db = nil)
      digest = Digest::SHA256.new
      digest << { schema: SCHEMA_VERSION, meta: translation_meta, books: book_rows }.to_json
      digest << introductions.to_json if study?
      each_book_of_verses do |rows|
        digest << rows.to_json
        yield rows if block_given?
      end
      CrossReferences::Lookup.new(translation, offline: true).each_export_batch do |links|
        digest << links.to_json
        next unless db

        db.execute_batch(REFERENCE_SQL)
        insert_rows(db, "INSERT INTO cross_references VALUES (?, ?, ?, ?, ?, ?, ?)", links)
      end
      digest.hexdigest
    end

    def study?
      return @study if defined?(@study)

      @study = introductions.any? || translation.verses.where.not(study_note_html: [ nil, "" ]).exists?
    end

    # Yields [position, chapter, verse, text, optional note] one book at a time, books in canonical
    # order. Loading a whole translation at once (~31k rows plus copies) pushed a 512 MB
    # instance over its memory limit; the largest book (Psalms) is ~2.5k rows.
    def each_book_of_verses
      columns = %w[books.position verses.chapter verses.verse_number verses.text]
      columns << "verses.study_note_html" if study?
      book_rows.each do |position, *|
        yield translation.verses
          .joins(:book)
          .where(books: { position: position })
          .order("verses.chapter", "verses.verse_number")
          .pluck(*columns)
      end
    end

    def books
      @books ||= BibleIndexBuilder.new(translation: translation).call
    end

    def introductions
      @introductions ||= books.filter_map do |book|
        [ book.position, book.introduction_html ] if book.introduction_html.present?
      end
    end

    def book_rows
      @book_rows ||= books.map do |book|
        [ book.position, book.book_id, book.name, book.testament, book.chapter_count ]
      end
    end

    def translation_meta
      {
        "translation_identifier" => translation.identifier,
        "translation_name" => translation.name,
        "translation_abbrev" => translation.abbrev,
        "language_code" => translation.language,
        "language_name" => translation.language_name,
        "license_note" => translation.note
      }
    end

    def insert_books(db)
      insert_rows(db, "INSERT INTO books (id, code, name, testament, chapters) VALUES (?, ?, ?, ?, ?)", book_rows)
      insert_rows(db, "INSERT INTO book_introductions (book_id, introduction_html) VALUES (?, ?)", introductions) if study?
    end

    def insert_verses(db)
      stmt = db.prepare("INSERT INTO verses (id, book_id, chapter, verse, text) VALUES (?, ?, ?, ?, ?)")
      notes = db.prepare("INSERT INTO verse_study_notes (verse_id, study_note_html) VALUES (?, ?)") if study?
      id = 0
      @source_digest = digest_content(db) do |rows|
        rows.each do |book, chapter, verse, text, note|
          stmt.execute(id += 1, book, chapter, verse, text)
          notes.execute(id, note) if note.present?
        end
      end
      @verse_count = id
    ensure
      notes&.close
      stmt&.close
    end

    def insert_meta(db)
      meta = translation_meta.merge(
        "schema_version" => SCHEMA_VERSION,
        "source_digest" => source_digest,
        "exported_at" => Time.current.utc.iso8601,
        "verse_count" => verse_count
      )
      rows = meta.map { |key, value| [ key, value.to_s ] }
      insert_rows(db, "INSERT INTO meta (key, value) VALUES (?, ?)", rows)
    end

    def insert_rows(db, sql, rows)
      stmt = db.prepare(sql)
      rows.each { |row| stmt.execute(row) }
    ensure
      stmt&.close
    end
  end
end
