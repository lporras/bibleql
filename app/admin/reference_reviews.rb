# frozen_string_literal: true

ActiveAdmin.register CrossReference, as: "Reference Review" do
  menu label: "Cross-references", priority: 4
  actions :index
  config.batch_actions = false
  config.sort_order = "updated_at_desc"
  includes :labels

  controller do
    around_action :review_language

    private

    def review_language(&action)
      I18n.with_locale(params[:lang] == "en" ? :en : :es, &action)
    end
  end

  %i[all pending approved undescribed withdrawn].each do |name|
    scope -> { I18n.t("references.review.#{name}") }, name, default: name == :all
  end

  filter :source, as: :string, label: -> { I18n.t("references.review.source_filter") }
  filter :target, as: :string, label: -> { I18n.t("references.review.target_filter") }

  action_item :editor do
    link_to I18n.t("references.review.editor"), admin_cross_references_path(lang: I18n.locale)
  end

  action_item :language do
    language = I18n.locale == :es ? "en" : "es"
    link_to language == "en" ? "English" : "Español", admin_reference_reviews_path(request.query_parameters.merge(lang: language))
  end

  index download_links: false, title: -> { I18n.t("references.title") } do
    column I18n.t("references.review.source"), :source do |row|
      code, coordinate = row.source.split
      [ CrossReferences::Passage::NAMES.fetch(I18n.locale.to_s).fetch(code), coordinate ].compact.join(" ")
    end
    column I18n.t("references.target"), :target do |row|
      CrossReferences::Passage.parse(row.target).reference(I18n.locale.to_s)
    end
    %w[es en].each do |locale|
      column locale.upcase do |row|
        label = row.labels.find { |item| item.locale == locale }
        if label
          strong I18n.t(label.approved? ? "references.approved" : "references.review.pending_label")
          para label.description
          small I18n.t("references.exclusive") if label.ntbt_only?
        else
          "—"
        end
      end
    end
    column I18n.t("references.review.actions") do |row|
      para I18n.t("references.review.hidden") if row.hidden?
      if row.source.include?(":")
        link_to I18n.t("references.review.open"), admin_cross_references_path(source: row.source, edit: row.id, lang: I18n.locale)
      else
        I18n.t("references.review.introduction")
      end
    end
  end
end
