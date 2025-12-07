class CreateTechnicalPrinciples < ActiveRecord::Migration[8.0]
  disable_ddl_transaction!

  def change
    # Enable pgvector extension if not already enabled
    enable_extension 'vector' unless extension_enabled?('vector')

    unless table_exists?(:technical_principles)
      create_table :technical_principles do |t|
        t.references :ai_patent_detail, null: false, foreign_key: true
        t.string :principle_text, null: false
        t.vector :embedding, limit: 1536  # text-embedding-3-small dimensions

        t.timestamps
      end
    end

    # Add HNSW index for fast similarity search using cosine distance
    unless index_exists?(:technical_principles, :embedding)
      add_index :technical_principles, :embedding,
                using: :hnsw,
                opclass: :vector_cosine_ops,
                algorithm: :concurrently
    end
  end
end
