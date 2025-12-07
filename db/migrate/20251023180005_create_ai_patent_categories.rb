class CreateAiPatentCategories < ActiveRecord::Migration[8.0]
  def change
    create_table :ai_patent_categories do |t|
      t.string :name, null: false
      t.boolean :default, default: false
      t.references :parent, foreign_key: { to_table: :ai_patent_categories }

      t.timestamps
    end
  end
end
