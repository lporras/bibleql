require "rails_helper"

RSpec.describe "Cross-reference administration", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:admin) { create(:admin_user, email: "editor@example.com", password: "password") }
  let(:translation) { create(:translation, identifier: "spa-ntbt", language: "spa") }
  let(:book) { create(:book) }
  let(:selection) { { edition: "spa-ntbt", source: "Génesis 1:1" } }
  let(:form) { selection.merge(target: "Genesis 1:2", es: "Creación", approve_es: "1", en: "Creation") }

  before do
    (1..3).each { |n| create(:verse, translation: translation, book: book, verse_number: n) }
  end

  it "requires an admin for reading, preview and writes" do
    get admin_cross_references_path
    expect(response).to redirect_to(new_admin_user_session_path)
    post admin_cross_references_path, params: form
    expect(CrossReference.count).to eq(0)
    get preview_admin_cross_references_path, params: form
    expect(response).to redirect_to(new_admin_user_session_path)
  end

  it "previews and edits in one frame with stale edit protection, audit, removal and restore" do
    sign_in admin
    get admin_cross_references_path, params: selection
    expect(response.body).to include('id="references"', "Referencias cruzadas")
    expect(response.body).to include("data-test-page-header", 'import "reference_editor"')
    assert_select("turbo-frame#references .panel form.formtastic")
    get preview_admin_cross_references_path, params: form.merge(lang: "en")
    expect(response.parsed_body["reference"]).to eq("Genesis 1:2")
    post admin_cross_references_path, params: form
    expect(response).to have_http_status(:see_other)
    follow_redirect!
    assert_select("turbo-frame#references table.data-table", text: /Creación/)
    row = CrossReference.sole
    expect(row.labels.where(approved: true).pluck(:locale)).to eq([ "es" ])
    edit = form.merge(lock_version: row.lock_version, es: "Revisión")
    patch admin_cross_reference_path(row), params: edit
    expect(row.reload.labels.find_by(locale: "es").description).to eq("Revisión")
    patch admin_cross_reference_path(row), params: edit
    expect(response).to have_http_status(:unprocessable_content)
    delete admin_cross_reference_path(row), params: selection.merge(lock_version: row.reload.lock_version)
    expect(row.reload.hidden).to be(true)
    post restore_admin_cross_reference_path(row), params: selection.merge(lock_version: row.lock_version)
    expect(row.reload.hidden).to be(false)
    expect(row.edits.order(:id).pluck(:action)).to eq(%w[create edit hide restore])
  end

  it "keeps the editor available after a bad source and supports English suggestions" do
    sign_in admin
    get admin_cross_references_path, params: selection.merge(source: "bogus", lang: "en")
    expect(response).to have_http_status(:unprocessable_content)
    assert_select("turbo-frame#references [role=alert]")
    assert_select("h2", text: "Cross-references")
    assert_select("turbo-frame#references a", text: "Español")
    get suggestions_admin_cross_references_path, params: { book: "Genesis" }
    expect(response.parsed_body).to eq("1" => [ 1, 2, 3 ])
  end

  it "shows one menu entry and distinguishes the link from its sources" do
    sign_in admin
    row = CrossReference.create!(source: "GEN 1:1", target: "GEN 1:2")
    row.evidences.create!(origin: "STUDY_CITATION", dataset: "ntbt")
    get admin_cross_references_path, params: selection
    assert_select "#main-menu a[href=?]", admin_reference_reviews_path, count: 1
    assert_select "#main-menu a[href=?]", admin_cross_references_path, count: 0
    assert_select "table.data-table button", text: "Retirar referencia", count: 1
    assert_select "table.data-table button", count: 1
    assert_select "table.data-table", text: /NTBT · Cita en una nota de estudio/
    assert_select "table.data-table", text: /Pasaje relacionado/

    row.evidences.create!(origin: "MANUAL", dataset: "bibleql")
    get admin_cross_references_path, params: selection.merge(lang: "en")
    assert_select "table.data-table button", text: "Disable source", count: 2
    assert_select "table.data-table button", text: "Withdraw reference", count: 1
  end

  it "keeps the NTBT heading private until approved and scoped to its source" do
    sign_in admin
    title = "La creación en Génesis"
    translation.verses.find_by!(verse_number: 1).update!(study_note_html: "<h3>#{title}</h3><p>Ver Génesis 1:2.</p>")
    row = CrossReference.create!(source: "GEN 1:1", target: "GEN 1:2")
    row.evidences.create!(origin: "STUDY_CITATION", dataset: "ntbt")
    row.evidences.create!(origin: "MANUAL", dataset: "bibleql")
    get admin_cross_references_path, params: selection.merge(edit: row.id)
    assert_select "blockquote", text: "Ver Génesis 1:2."
    assert_select "button", text: "Usar sugerencia"
    expect(row.labels).to be_empty

    lookup = CrossReferences::Lookup.new(translation)
    draft = selection.merge(target: row.target, es: title, ntbt_only: "1")
    patch admin_cross_reference_path(row), params: draft.merge(lock_version: row.lock_version)
    expect(lookup.call(book: "GEN", chapter: 1, verse: 1).sole[:help_text]).to be_nil
    expect(lookup.enum_for(:each_export_batch).first.pluck(4).compact).to be_empty
    get admin_cross_references_path, params: selection.merge(edit: row.id)
    assert_select "button", text: "Usar sugerencia", count: 0
    assert_select "input[name=es][value=?]", title

    patch admin_cross_reference_path(row), params: draft.merge(lock_version: row.reload.lock_version, approve_es: "1", ntbt_only: "0")
    expect(row.labels.reload.sole.ntbt_only).to be(true)
    expect(lookup.call(book: "GEN", chapter: 1, verse: 1).sole[:help_text]).to eq(title)
    expect(lookup.enum_for(:each_export_batch).first.pluck(4).compact).to eq([ title ])
    patch admin_cross_reference_path(row), params: draft.merge(target: "GEN 1:3", lock_version: row.reload.lock_version)
    expect(response).to have_http_status(:unprocessable_content)
    expect(row.reload.hidden).to be(false)

    other = create(:translation, identifier: "spa-other", language: "spa")
    (1..2).each { |n| create(:verse, translation: other, book: book, verse_number: n) }
    shared = CrossReferences::Lookup.new(other)
    expect(shared.call(book: "GEN", chapter: 1, verse: 1).sole[:help_text]).to be_nil
    expect(shared.enum_for(:each_export_batch).first.pluck(4).compact).to be_empty
  end

  it "rejects duplicates, broken destinations and self references" do
    sign_in admin
    post admin_cross_references_path, params: form
    [ "GEN 1:2", "GEN 1:1", "GEN 1:4", "bogus" ].each do |target|
      post admin_cross_references_path, params: form.merge(target: target)
      expect(response).to have_http_status(:unprocessable_content)
    end
    expect(CrossReference.count).to eq(1)
  end

  it "can hide inherited evidence for one verse without affecting other verses" do
    sign_in admin
    row = CrossReference.create!(source: "GEN 1", target: "GEN 1:3")
    row.evidences.create!(origin: "CHAPTER_INTRO", dataset: "ntbt")
    delete admin_cross_reference_path(row), params: selection.merge(lock_version: row.lock_version)
    resolver = CrossReferences::Lookup.new(translation)
    expect(resolver.call(book: "GEN", chapter: 1, verse: 1)).to be_empty
    expect(resolver.call(book: "GEN", chapter: 1, verse: 2).size).to eq(1)
  end
end
