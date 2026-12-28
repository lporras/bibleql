require "rails_helper"

RSpec.describe RefreshCrossReferencePackagesJob do
  it "groups edits and schedules only licensed Spanish editions" do
    bible = create(:translation, language: "spa", identifier: "spa-rv1909", offline_downloadable: true)
    create(:translation, language: "spa", identifier: "spa-nvi")
    create(:translation, offline_downloadable: true)
    row = CrossReference.create!(source: "GEN 1:1", target: "GEN 1:2")
    old, latest = 2.times.map { row.edits.create!(action: "edit") }
    allow(OfflinePackages).to receive(:configured?).and_return(true)
    allow(OfflinePackages).to receive(:enqueue_export)
    described_class.perform_now(old.id)
    expect(OfflinePackages).not_to have_received(:enqueue_export)
    described_class.perform_now(latest.id)
    expect(OfflinePackages).to have_received(:enqueue_export).once.with(bible)
  end
end
