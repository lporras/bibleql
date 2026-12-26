class AddStudyMaterial < ActiveRecord::Migration[8.1]
  def change
    add_column :book_names, :introduction_html, :text
    add_column :verses, :study_note_html, :text
  end
end
