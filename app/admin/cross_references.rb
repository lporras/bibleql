# frozen_string_literal: true

ActiveAdmin.register_page "Cross References" do
  menu false

  action_item :pending_reviews do
    link_to message("review.pending"), admin_reference_reviews_path(scope: "pending", lang: @lang)
  end

  action_item :reviews do
    link_to message(:review_list), admin_reference_reviews_path(lang: @lang)
  end

  controller do
    include Admin::CrossReferenceActions
  end

  content title: proc { message(:title) } do
    render "admin/cross_references/workspace"
  end
end
