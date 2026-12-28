class AddReferenceEvidenceHint < ActiveRecord::Migration[8.1]
  def change
    add_column :cross_reference_evidences, :hint, :string
  end
end
