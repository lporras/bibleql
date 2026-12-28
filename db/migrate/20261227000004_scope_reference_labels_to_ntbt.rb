class ScopeReferenceLabelsToNtbt < ActiveRecord::Migration[8.1]
  def change
    add_column :cross_reference_labels, :ntbt_only, :boolean, default: false, null: false
  end
end
