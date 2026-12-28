module Sources
  class ReferenceCoverageSource < GraphQL::Dataloader::Source
    def fetch(translations)
      active = CrossReferenceEvidence.joins(:cross_reference)
        .where(hidden: false, active: true, cross_references: { hidden: false }).distinct.pluck(:dataset)
      translations.map { |translation| CrossReferenceEvidence.datasets(translation).intersect?(active) }
    end
  end
end
