class CrossReference < ApplicationRecord
  CATEGORIES = %w[RELATED PARALLEL THEMATIC QUOTATION].freeze

  has_many :evidences, class_name: "CrossReferenceEvidence", dependent: :destroy
  has_many :labels, class_name: "CrossReferenceLabel", dependent: :destroy
  has_many :edits, class_name: "CrossReferenceChange", dependent: :destroy

  validates :category, inclusion: { in: CATEGORIES }
  validates :source, :target, presence: true
  validates :target, uniqueness: { scope: :source }
  validate do
    errors.add(:target, "cannot point to itself") if source == target
  end

  def self.from_context(book, chapter, verse, include_book: false)
    keys = []
    keys << book if include_book || chapter.nil?
    keys << "#{book} #{chapter}" if chapter
    keys << "#{book} #{chapter}:#{verse}" if verse
    scope = where(source: keys)
    chapter && !verse ? scope.or(where("source LIKE ?", "#{book} #{chapter}:%")) : scope
  end
end
