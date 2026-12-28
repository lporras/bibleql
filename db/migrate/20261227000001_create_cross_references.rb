class CreateCrossReferences < ActiveRecord::Migration[8.1]
  def change
    # Canonical keys survive translation reimports and changes to Verse IDs.
    create_table :cross_references do |t|
      t.string :source, null: false
      t.string :target, null: false
      t.string :category, null: false, default: "RELATED"
      t.boolean :hidden, null: false, default: false
      t.integer :lock_version, null: false, default: 0
      t.timestamps
      t.index [ :source, :target ], unique: true
      t.index :target
      t.check_constraint "source <> target"
    end

    create_table :cross_reference_evidences do |t|
      t.references :cross_reference, null: false, foreign_key: true
      t.string :origin, null: false
      t.string :dataset, null: false
      t.boolean :active, null: false, default: true
      t.boolean :hidden, null: false, default: false
      t.timestamps
      t.index [ :dataset, :cross_reference_id, :origin ], unique: true, name: "unique_reference_evidence"
    end

    create_table :cross_reference_labels do |t|
      t.references :cross_reference, null: false, foreign_key: true
      t.string :locale, null: false
      t.string :description, null: false
      t.boolean :approved, null: false, default: false
      t.timestamps
      t.index [ :cross_reference_id, :locale ], unique: true
    end

    create_table :cross_reference_changes do |t|
      t.references :cross_reference, null: false, foreign_key: true
      t.references :admin_user, foreign_key: { on_delete: :nullify }
      t.string :action, null: false
      t.jsonb :details, null: false, default: {}
      t.timestamps
    end
  end
end
