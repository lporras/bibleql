# frozen_string_literal: true

ActiveAdmin.register_page "Cross References" do
  menu label: "Cross-references", priority: 4

  controller do
    include Admin::CrossReferenceActions
  end

  content title: proc { message(:title) } do
    render "admin/cross_references/workspace"
  end
end
