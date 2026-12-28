module Types
  class CrossReferenceLocaleType < Types::BaseEnum
    description "Language for the citation and its description, independent of the Bible."
    value "ES", value: "es", description: "Spanish"
    value "EN", value: "en", description: "English"
  end
end
