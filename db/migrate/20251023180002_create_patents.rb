class CreatePatents < ActiveRecord::Migration[8.0]
  def change
    create_table :patents do |t|
      t.string :external_id, null: false

      t.timestamps
    end

    add_index :patents, :external_id, unique: true
  end
end
