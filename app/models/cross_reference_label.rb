class CrossReferenceLabel < ApplicationRecord
  belongs_to :cross_reference
  validates :description, presence: true, length: { maximum: 250 }
  validates :locale, inclusion: { in: %w[es en] }
end
