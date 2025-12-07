class CreatePatentDetails < ActiveRecord::Migration[8.0]
  def change
    create_table :patent_details do |t|
      t.references :patent, null: false, foreign_key: true
      t.string :external_id
      t.string :data_source
      t.string :title
      t.text :abstract
      t.text :description
      t.date :filling_date
      t.date :priority_date
      t.date :publication_date
      t.jsonb :current_assignees, default: []

      t.timestamps
    end
  end
end
