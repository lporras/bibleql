require "rails_helper"

RSpec.describe CrossReferences::Lookup do
  let(:bible) { create(:translation, identifier: "spa-ntbt", language: "spa", offline_downloadable: true) }
  let(:gen) { create(:book) }
  let(:rom) { create(:book, position: 45, book_id: "ROM") }
  let(:lookup) { described_class.new(bible) }
  let(:admin) { create(:admin_user, email: "admin@example.com", password: "password") }
  let(:editor) { CrossReferences::Editor.new(admin, bible, "GEN 1:1") }
  let(:data) do
    { "codigo" => "GEN", "intro" => "<p>Romans 4:1-2</p>", "capitulos" => [
      { "numero" => 1, "intro" => "Romanos 4:1–2", "versiculos" => [
        { "numero" => 1, "texto" => "In the beginning God created the heavens and the earth.",
          "referencias" => "Romanos 4:1–2", "nota" => "<p>Romanos 4:1-2</p><h3>Relaciones bíblicas</h3><li>Romanos 4:1–2</li>" }
      ] }
    ] }
  end

  before do
    create(:verse, translation: bible, book: gen)
    (1..3).each { |n| create(:verse, translation: bible, book: rom, chapter: 4, verse_number: n) }
    stub_const("CrossReferences::Passage::CODES", %w[GEN ROM])
  end

  def import(dry_run: false)
    file = Tempfile.new
    file.write({ schema: 3, idioma: "es", version: "NTBT", edicion: "estudio", libros: [
      data, { codigo: "ROM", intro: "", capitulos: [ { numero: 4, versiculos: (1..3).map do |n|
        { numero: n, texto: "In the beginning God created the heavens and the earth.", nota: "" }
      end } ] }
    ] }.to_json)
    file.close
    CrossReferences::Importer.new.call(file.path, dry_run: dry_run)
  ensure
    file.unlink
  end

  def results
    lookup.call(book: "GEN", chapter: 1, verse: 1)
  end

  it "normalizes bilingual ranges and rejects invalid or ambiguous input" do
    parser = CrossReferences::Passage
    expect(parser.parse("Génesis 1:31–2:3").reference("en")).to eq("Genesis 1:31–2:3")
    expect(parser.parse("1 Corinthians 13:4-7").reference("es")).to eq("1 Corintios 13:4–7")
    expect(parser.parse("Juan 3:16")).to eq(parser.parse("John 3:16"))
    expect(parser.parse("3:16")).to be_nil
    expect(parser.parse("Rom 4:3-1")).to be_nil
    expect(parser.parse("Rom 4:0")).to be_nil
    expect(parser.parse("Rom 4:1-1").reference).to eq("ROM 4:1")
  end

  it "deduplicates after filtering and preserves each origin and introduction scope" do
    expect { import(dry_run: true) }.not_to change(CrossReference, :count)
    expect { 2.times { import } }.to change(CrossReferenceEvidence, :count).by(5)
    expect(results.sole[:origins]).to eq(%w[EDITORIAL STUDY_RELATION STUDY_CITATION CHAPTER_INTRO])
    expect(lookup.call(book: "GEN").sole[:origins]).to eq([ "BOOK_INTRO" ])
    expect(lookup.call(book: "GEN", chapter: 1, include_book_introduction: true).sole[:origins].size).to eq(5)
    data["capitulos"][0]["versiculos"][0].delete("referencias")
    import
    expect(results.sole[:origins]).not_to include("EDITORIAL")
  end

  it "limits editorial sources to permitted editions before grouping" do
    import
    bible.update!(identifier: "spa-other")
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("NTBT_REFERENCE_CHANNELS", "").and_return("")
    expect(results).to be_empty
    editor.save(nil, { target: "Romanos 4:3" }.with_indifferent_access)
    expect(results.sole[:origins]).to eq([ "MANUAL" ])
    allow(ENV).to receive(:fetch).with("NTBT_REFERENCE_CHANNELS", "").and_return("api")
    expect(described_class.new(bible).call(book: "GEN", chapter: 1, verse: 1).size).to eq(2)
    expect(described_class.new(bible, offline: true).call(book: "GEN", chapter: 1, verse: 1).size).to eq(1)
    bible.update!(language: "eng")
    expect(described_class.new(bible).call(book: "GEN")).to be_empty
  end

  it "ignores incomplete ranges and rolls back mismatched editions" do
    import
    bible.verses.find_by!(book: rom, verse_number: 2).destroy!
    expect(results).to be_empty
    expect { import }.to raise_error(ArgumentError, /ntbt:import/)
  end

  it "preserves separate list items, suppressions and publisher hints across imports" do
    verse = data["capitulos"][0]["versiculos"][0]
    verse["nota"] = "<h3>Relaciones bíblicas</h3><ul><li>Romanos 4:2: Una cita</li><li>Romanos 4:3: Otra cita</li></ul>"
    import
    expect(results.find { |r| r[:reference] == "Romanos 4:3" }[:help_text]).to eq("Otra cita")
    row = CrossReference.find_by!(target: "ROM 4:3")
    editor.visibility(row, true, { lock_version: row.lock_version })
    verse["nota"].sub!("Otra cita", "Revisada")
    import
    expect(row.reload.evidences.sole.hint).to eq("Revisada")
    expect(results.pluck(:reference)).not_to include("Romanos 4:3")
  end

  it "resolves reviewed exceptions and skips missing targets" do
    stub_const("CrossReferences::Mapping::RULES", { "spa-ntbt" => { "ROM 4:1" => "ROM 4:3", "ROM 4:2" => nil } })
    editor.save(nil, { target: "ROM 4:1" }.with_indifferent_access)
    editor.save(nil, { target: "ROM 4:2" }.with_indifferent_access)
    expect(results.sole[:reference]).to eq("Romanos 4:3")
  end

  it "rejects invalid contexts and advertises accessible datasets" do
    expect { lookup.call(book: "GEN", verse: 1) }.to raise_error(ArgumentError)
    expect { lookup.call(book: "GEN", chapter: 99) }.to raise_error(ArgumentError)
    import
    result = BibleqlSchema.execute("{ translations { hasCrossReferences } }")
    expect(result.dig("data", "translations").sole["hasCrossReferences"]).to be(true)
  end

  it "includes optional v1 rows and only approved captions in the file and digest" do
    builder = -> { OfflinePackages::Builder.new(bible) }
    original = builder.call.source_digest
    editor.save(nil, { target: "ROM 4:1-2", es: "Fe", approve_es: "1", en: "Draft" }.with_indifferent_access)
    expect(builder.call.source_digest).not_to eq(original)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "example.sqlite")
      builder.call.build(path)
      SQLite3::Database.open(path) do |db|
        expect(db.get_first_value("PRAGMA user_version")).to eq(1)
        expect(db.execute("SELECT source, target, help_es, help_en FROM cross_references")).to eq([ [ "GEN 1:1", "ROM 4:1-2", "Fe", nil ] ])
      end
    end
  end

  it "resolves both languages in one query with stable pagination" do
    editor.save(nil, { target: "Rom 4:1", es: "Fe", approve_es: "1" }.with_indifferent_access)
    editor.save(nil, { target: "Rom 4:2" }.with_indifferent_access)
    result = BibleqlSchema.execute(<<~GRAPHQL).to_h
      {
        es: crossReferences(translation:"spa-ntbt", book:"GEN", chapter:1, verse:1, first:1) {
          nodes { reference helpText target { bookId } } pageInfo { hasNextPage endCursor }
        }
        en: crossReferences(translation:"spa-ntbt", book:"GEN", chapter:1, locale:EN) { nodes { reference helpText } }
      }
    GRAPHQL
    expect(result["errors"]).to be_nil
    expect(result.dig("data", "es", "nodes").sole).to include("helpText" => "Fe", "reference" => "Romanos 4:1")
    expect(result.dig("data", "es", "pageInfo", "hasNextPage")).to be(true)
    expect(result.dig("data", "en", "nodes").first).to eq("reference" => "Romans 4:1", "helpText" => nil)
  end
end
