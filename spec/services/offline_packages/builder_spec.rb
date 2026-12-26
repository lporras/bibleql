require "rails_helper"

RSpec.describe OfflinePackages::Builder do
  let(:translation) do
    create(:translation, identifier: "spa-test", name: "Biblia de Prueba", language: "spa",
      language_name: "Spanish", abbrev: "BP", note: "Public Domain", offline_downloadable: true)
  end
  let(:genesis) { create(:book, book_id: "GEN", name: "Genesis", testament: "OT", position: 1) }
  let(:john) { create(:book, book_id: "JHN", name: "John", testament: "NT", position: 43) }
  let(:path) { Rails.root.join("tmp", "builder_spec_#{Process.pid}.sqlite").to_s }

  before do
    create(:book_name, translation: translation, book: genesis, name: "Génesis")
    create(:book_name, translation: translation, book: john, name: "Juan")
    # Created out of canonical order on purpose
    create(:verse, translation: translation, book: john, chapter: 3, verse_number: 16,
      text: "Porque de tal manera amó Dios al mundo")
    create(:verse, translation: translation, book: genesis, chapter: 1, verse_number: 2,
      text: "y el Espíritu de Dios se movía sobre la faz de las aguas")
    create(:verse, translation: translation, book: genesis, chapter: 1, verse_number: 1,
      text: "En el principio creó Dios los cielos y la tierra")
  end

  after { FileUtils.rm_f(path) }

  def build_and_open
    described_class.new(translation).build(path)
    SQLite3::Database.new(path, readonly: true)
  end

  def read_chapter(db, code, chapter)
    # Queries used by the original BibleQL Reader.
    id, name = db.get_first_row("SELECT id, name FROM books WHERE code = ?", [ code ])
    verses = db.execute("SELECT verse, text FROM verses WHERE book_id = ? AND chapter = ? ORDER BY verse", [ id, chapter ])
    [ name, verses ]
  end

  def study_available?(db)
    db.get_first_value(<<~SQL) == 2
      SELECT count(*) FROM sqlite_master
      WHERE type = 'table' AND name IN ('book_introductions', 'verse_study_notes')
    SQL
  end

  it "keeps v1 unchanged for translations without study content" do
    db = build_and_open
    expect(study_available?(db)).to be(false)
    expect(read_chapter(db, "JHN", 3)).to eq([ "Juan", [ [ 16, "Porque de tal manera amó Dios al mundo" ] ] ])
  ensure
    db&.close
  end

  it "links study HTML to local v1 IDs without indexing commentary as Scripture" do
    translation.book_names.find_by!(book: john).update!(introduction_html: "<p>Introducción</p>")
    translation.verses.find_by!(book: john).update!(study_note_html: "<p>Comentario</p>")
    digest = described_class.new(translation).source_digest
    db = build_and_open
    expect(db.get_first_value("PRAGMA application_id")).to eq(0x42514C31)
    expect(db.get_first_value("SELECT value FROM meta WHERE key = 'schema_version'")).to eq("1")
    expect(read_chapter(db, "JHN", 3)).to eq([ "Juan", [ [ 16, "Porque de tal manera amó Dios al mundo" ] ] ])
    expect(study_available?(db)).to be(true)
    rows = db.execute(<<~SQL)
      SELECT b.code, v.verse, i.introduction_html, n.study_note_html
      FROM verses v JOIN books b ON b.id = v.book_id
      LEFT JOIN book_introductions i ON i.book_id = b.id
      LEFT JOIN verse_study_notes n ON n.verse_id = v.id
      ORDER BY v.id
    SQL
    expect(rows).to eq([
      [ "GEN", 1, nil, nil ], [ "GEN", 2, nil, nil ],
      [ "JHN", 16, "<p>Introducción</p>", "<p>Comentario</p>" ]
    ])
    expect(db.get_first_value("PRAGMA user_version")).to eq(1)
    expect(db.execute("PRAGMA foreign_key_check")).to be_empty
    expect(db.execute("SELECT * FROM book_introductions")).to eq([ [ 43, "<p>Introducción</p>" ] ])
    expect(db.execute("SELECT * FROM verse_study_notes")).to eq([ [ 3, "<p>Comentario</p>" ] ])
    expect(db.execute("SELECT rowid FROM verses_fts WHERE verses_fts MATCH 'Comentario'")).to be_empty
    expect(db.get_first_value("SELECT value FROM meta WHERE key = 'source_digest'")).to eq(digest)
  ensure
    db&.close
  end

  it "detects notes and introductions independently when deciding to republish" do
    digest = -> { described_class.new(translation.reload).source_digest }
    verse = translation.verses.first
    name = translation.book_names.first
    expect { verse.update!(study_note_html: "Note") }.to change(&digest)
    expect { verse.update!(study_note_html: "Revised") }.to change(&digest)
    expect { verse.update!(study_note_html: nil) }.to change(&digest)
    expect { name.update!(introduction_html: "Intro") }.to change(&digest)
    expect { name.update!(introduction_html: "Revised") }.to change(&digest)
  end

  it "has FTS5 compiled into the bundled SQLite" do
    db = SQLite3::Database.new(":memory:")
    expect(db.get_first_value("SELECT sqlite_compileoption_used('ENABLE_FTS5')")).to eq(1)
  ensure
    db&.close
  end

  it "refuses a translation that is not offline-downloadable" do
    translation.update!(offline_downloadable: false)
    expect { described_class.new(translation) }.to raise_error(OfflinePackages::NotDownloadable)
  end

  it "stamps the file with the BQL1 application id and schema version" do
    db = build_and_open
    expect(db.get_first_value("PRAGMA application_id")).to eq(0x42514C31)
    expect(db.get_first_value("PRAGMA user_version")).to eq(1)
    expect(db.get_first_value("PRAGMA journal_mode")).to eq("delete")
    expect(db.get_first_value("PRAGMA integrity_check")).to eq("ok")
  ensure
    db&.close
  end

  it "writes books with localized names and chapter counts" do
    db = build_and_open
    rows = db.execute("SELECT id, code, name, testament, chapters FROM books ORDER BY id")
    expect(rows).to eq([ [ 1, "GEN", "Génesis", "OT", 1 ], [ 43, "JHN", "Juan", "NT", 1 ] ])
  ensure
    db&.close
  end

  it "assigns verse ids in canonical order" do
    db = build_and_open
    rows = db.execute("SELECT id, book_id, chapter, verse FROM verses ORDER BY id")
    expect(rows).to eq([ [ 1, 1, 1, 1 ], [ 2, 1, 1, 2 ], [ 3, 43, 3, 16 ] ])
  ensure
    db&.close
  end

  it "writes the meta table" do
    db = build_and_open
    meta = db.execute("SELECT key, value FROM meta").to_h
    expect(meta).to include(
      "schema_version" => "1", "translation_identifier" => "spa-test", "translation_name" => "Biblia de Prueba",
      "language_code" => "spa", "language_name" => "Spanish", "license_note" => "Public Domain", "verse_count" => "3"
    )
    expect(meta["source_digest"]).to eq(described_class.new(translation).source_digest)
    expect { Time.iso8601(meta["exported_at"]) }.not_to raise_error
  ensure
    db&.close
  end

  it "builds a diacritic-insensitive full-text index" do
    db = build_and_open
    ids = db.execute("SELECT rowid FROM verses_fts WHERE verses_fts MATCH 'espiritu'").flatten
    expect(ids).to eq([ 2 ])
  ensure
    db&.close
  end

  describe "#source_digest" do
    it "is stable for unchanged data and changes when a verse changes" do
      digest = described_class.new(translation).source_digest
      expect(described_class.new(translation).source_digest).to eq(digest)

      translation.verses.first.update!(text: "changed")
      expect(described_class.new(translation).source_digest).not_to eq(digest)
    end
  end
end
