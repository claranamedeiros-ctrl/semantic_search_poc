class CreateAiPatentDetails < ActiveRecord::Migration[8.0]
  def change
    create_table :ai_patent_details do |t|
      t.references :patent, null: false, foreign_key: true
      t.references :parent_category, foreign_key: { to_table: :ai_patent_categories }
      t.references :subcategory, foreign_key: { to_table: :ai_patent_categories }
      t.string :field_of_invention
      t.string :status, null: false, default: 'processing'
      t.string :status_message
      t.string :summary
      t.jsonb :technical_principles, default: []

      t.timestamps
    end

    # Remove existing index (created by t.references) and add unique one
    remove_index :ai_patent_details, :patent_id
    add_index :ai_patent_details, :patent_id, unique: true
    add_index :ai_patent_details, :technical_principles, using: :gin
  end
end
