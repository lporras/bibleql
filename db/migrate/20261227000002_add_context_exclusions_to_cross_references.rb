class AddContextExclusionsToCrossReferences < ActiveRecord::Migration[8.1]
  def change
    add_column :cross_references, :excluded_sources, :string, array: true, null: false, default: []
  end
end
