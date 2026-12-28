module Types
  class CrossReferenceTargetType < Types::BaseObject
    description "Canonical book code and inclusive bounds of a cross-reference."
    field :book_id, String, null: false, description: "Canonical book code such as ROM."
    field :start_chapter, Integer, null: false, description: "First chapter."
    field :start_verse, Integer, null: false, description: "First verse in the first chapter."
    field :end_chapter, Integer, null: false, description: "Last chapter."
    field :end_verse, Integer, null: false, description: "Last verse in the last chapter."
  end
end
