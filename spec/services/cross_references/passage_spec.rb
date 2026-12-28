# frozen_string_literal: true

require "rails_helper"

RSpec.describe CrossReferences::Passage do
  %w[es en].each do |locale|
    it "round-trips every canonical book in #{locale}" do
      names = described_class::NAMES.fetch(locale)
      expect(names.keys).to match_array(BibleImporter::CANONICAL_BOOK_IDS)

      names.each do |code, name|
        expect(described_class.parse("#{name} 1:1").reference).to eq("#{code} 1:1")
      end
    end
  end

  it "recognizes alternate book names and abbreviations" do
    expect(described_class.parse("Hechos de los Apóstoles 2:1").reference).to eq("ACT 2:1")
    expect(described_class.parse("Jn. 3:16").reference("en")).to eq("John 3:16")
  end
end
