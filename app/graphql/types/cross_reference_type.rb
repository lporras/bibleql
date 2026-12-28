module Types
  class CrossReferenceType < Types::BaseObject
    description "A related passage in the selected Bible, with matching sources combined."
    field :reference, String, null: false, description: "Readable citation in the requested interface language."
    field :help_text, String, description: "Approved description in this locale, or null if unavailable."
    field :category, String, null: false, description: "Relationship category such as RELATED or PARALLEL."
    field :origins, [ String ], null: false, description: "Distinct editorial origins including study notes and introductions."
    field :target, Types::CrossReferenceTargetType, null: false, description: "Inclusive coordinates for opening the related passage."
  end
end
