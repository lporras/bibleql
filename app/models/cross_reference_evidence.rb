class CrossReferenceEvidence < ApplicationRecord
  belongs_to :cross_reference

  def self.datasets(translation, offline: false)
    return [] unless translation.language == "spa"

    permitted = ENV.fetch("NTBT_REFERENCE_CHANNELS", "").split(",")
    shared = permitted.include?(offline ? "offline" : "api")
    shared || translation.identifier == "spa-ntbt" ? %w[bibleql ntbt] : %w[bibleql]
  end
end
