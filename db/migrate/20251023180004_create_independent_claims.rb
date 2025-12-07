class CreateIndependentClaims < ActiveRecord::Migration[8.0]
  def change
    create_table :independent_claims do |t|
      t.references :patent, null: false, foreign_key: true
      t.references :patent_detail, foreign_key: true
      t.integer :number
      t.text :text
      t.integer :word_count

      t.timestamps
    end
  end
end
