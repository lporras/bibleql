require "rails_helper"

RSpec.describe CrossReferences::NoteContext do
  let(:html) do
    <<~HTML
      <h3>Una promesa en Daniel</h3>
      <p>Ver <b>Daniel 7:13–14</b>.</p>
      <p>También Efesios 1:20–23.</p>
      <h3>Aplicación</h3>
      <p>Mateo 11:27, 28</p>
    HTML
  end

  it "matches the exact range and avoids assigning the same title to other books" do
    note = described_class.new(html, "DAN 7:13-14")
    expect(note.suggestion).to eq("Una promesa en Daniel")
    expect(note.paragraphs).to eq([ "Ver Daniel 7:13–14." ])
    expect(described_class.new(html, "DAN 7:13").paragraphs).to be_empty
    expect(described_class.new(html, "EPH 1:20-23").suggestion).to be_nil
  end

  it "distinguishes numbered books and ignores competing titles" do
    note = "<h3>La enseñanza de 1 Juan</h3><p>Juan 1:1</p>"
    expect(described_class.new(note, "JHN 1:1").suggestion).to be_nil
    note = html + "<h3>Otro título sobre Daniel</h3><p>Daniel 7:13-14</p>"
    expect(described_class.new(note, "DAN 7:13-14").suggestion).to be_nil
  end

  it "keeps context for a comma-separated verse under a generic heading" do
    note = described_class.new(html, "MAT 11:28")
    expect(note.paragraphs).to eq([ "Mateo 11:27, 28" ])
    expect(note.suggestion).to be_nil
  end
end
