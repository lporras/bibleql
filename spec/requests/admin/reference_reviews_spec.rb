require "rails_helper"

RSpec.describe "Cross-reference reviews", type: :request do
  include Devise::Test::IntegrationHelpers

  let(:admin) { create(:admin_user, email: "review@example.com", password: "password") }
  let(:link) { CrossReference.create!(source: "MAT 28:18", target: "DAN 7:13-14") }

  it "protects the review list" do
    get admin_reference_reviews_path
    expect(response).to redirect_to(new_admin_user_session_path)
  end

  it "counts a link once and keeps it pending until every saved caption is approved" do
    sign_in admin
    es = link.labels.create!(locale: "es", description: "Reino")
    en = link.labels.create!(locale: "en", description: "Kingdom")
    CrossReference.create!(source: "MAT 28", target: "DAN 7:15")

    get admin_root_path
    assert_select 'a[href=?]', admin_reference_reviews_path(scope: "pending"), text: "Review pending descriptions (1)"
    es.update!(approved: true)
    get admin_reference_reviews_path(scope: "pending")
    expect(response).to have_http_status(:ok)
    assert_select "tbody tr", count: 1
    assert_select "tbody", text: /Mateo 28:18.*Daniel 7:13–14.*Aprobada.*Reino.*Pendiente.*Kingdom/m
    assert_select 'a[href=?]', admin_cross_references_path(edit: link.id, source: link.source, lang: "es"), text: "Revisar"
    expect(CrossReference.approved).to be_empty
    en.update!(approved: true)
    expect(CrossReference.pending).to be_empty
    get admin_reference_reviews_path(scope: "approved", lang: "en")
    assert_select "tbody tr", count: 1
    assert_select "tbody", text: /Matthew 28:18.*Kingdom/m
    get admin_reference_reviews_path(scope: "undescribed")
    assert_select "tbody tr", count: 1
    assert_select "tbody", text: /Introducción/
  end

  it "filters by passage and identifies withdrawn links" do
    sign_in admin
    link.update!(hidden: true)
    CrossReference.create!(source: "MAT 28:18", target: "EPH 1:20-23")
    get admin_reference_reviews_path(q: { target_cont: "DAN" })
    assert_select "tbody tr", count: 1
    assert_select "tbody", text: /Retirada/
  end
end
