require "rails_helper"

RSpec.describe NtbtImporter do
  let(:book) { Book.create!(book_id: "GEN", position: 1, name: "Genesis", testament: "OT") }
  let(:data) do
    {
      schema: 3, version: "NTBT", idioma: "es", edicion: "estudio",
      libros: [ { codigo: book.book_id, nombre: "Génesis", intro: "<p>Intro</p>",
        capitulos: [ { numero: 1, versiculos: [ { numero: 1, texto: "Texto", nota: "<p>Nota</p>" } ] } ] } ]
    }
  end

  def run_import
    Tempfile.create do |file|
      File.write(file.path, data.to_json)
      described_class.new.import!(file.path)
    end
  end

  it "imports once and exposes commentary separately from Scripture" do
    stub_const("BibleImporter::CANONICAL_BOOK_IDS", [ "GEN" ])
    2.times { run_import }
    expect(Translation.find_by!(identifier: "spa-ntbt").verses.count).to eq(1)
    result = BibleqlSchema.execute(<<~GRAPHQL)
      {
        translation(identifier: "spa-ntbt") { books { name introductionHtml } }
        verse(translation: "spa-ntbt", book: "GEN", chapter: 1, verse: 1) { text studyNoteHtml }
      }
    GRAPHQL
    expect(result["errors"]).to be_nil
    expect(result.dig("data", "verse")).to eq("text" => "Texto", "studyNoteHtml" => "<p>Nota</p>")
    expect(result.dig("data", "translation", "books")).to eq([ { "name" => "Génesis", "introductionHtml" => "<p>Intro</p>" } ])
  end

  it "removes the temporary download if the import fails" do
    importer = described_class.new
    directory = nil
    allow(importer).to receive(:system).and_return(true)
    allow(importer).to receive(:import!) do |path|
      directory = File.dirname(path)
      raise ArgumentError, "Invalid edition"
    end

    expect { importer.import_latest! }.to raise_error(ArgumentError, "Invalid edition")
    expect(Dir.exist?(directory)).to be(false)
  end

  it "rejects incomplete editions" do
    expect { run_import }.to raise_error(ArgumentError, /66 canonical/)
  end
end
