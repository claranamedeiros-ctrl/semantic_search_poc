# frozen_string_literal: true

# == Schema Information
#
# Table name: technical_principles
#
#  id                  :bigint           not null, primary key
#  embedding           :vector(1536)
#  principle_text      :string           not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  ai_patent_detail_id :bigint           not null
#
# Indexes
#
#  index_technical_principles_on_ai_patent_detail_id  (ai_patent_detail_id)
#  index_technical_principles_on_embedding            (embedding) USING hnsw
#
# Foreign Keys
#
#  fk_rails_...  (ai_patent_detail_id => ai_patent_details.id)
#
class TechnicalPrinciple < ApplicationRecord
  belongs_to :ai_patent_detail, class_name: 'AI::PatentDetail'

  # Use neighbor gem for pgvector support
  has_neighbors :embedding

  validates :principle_text, presence: true
  validates :embedding, presence: true, on: :update

  # Generate embedding before validation on create
  before_validation :generate_embedding, on: :create

  # Search by semantic similarity
  scope :search_by_similarity, lambda { |query_text, limit: 20|
    return none if query_text.blank?

    # Generate embedding for the query
    result = RubyLLM.embed(query_text)
    query_embedding = result.vectors

    # Find nearest neighbors using cosine distance
    nearest_neighbors(:embedding, query_embedding, distance: 'cosine')
      .limit(limit)
  }

  # Search by semantic similarity using softmin-weighted scoring
  # This gives exponentially more weight to closer matches (smaller distances)
  #
  # Parameters:
  #   query_text: The search query string
  #   beta: Controls weight distribution (higher = more weight on best matches)
  #         - beta = 0: simple average (all principles equal weight)
  #         - beta = 5: strong preference for best matches (recommended)
  #         - beta = 10+: very strong preference (almost pure minimum)
  #   limit: Maximum number of patents to return
  #
  # Returns: Array of hashes with:
  #   - ai_patent_detail_id: Patent detail ID
  #   - softmin_score: Weighted score (lower = more similar)
  #   - principle_texts: Array of principle texts ordered by similarity
  #   - distances: Array of distances ordered by similarity
  #   - principle_count: Number of principles for this patent
  scope :search_with_softmin, lambda { |query_text, beta: 5.0, limit: 20|
    return [] if query_text.blank?

    # Generate embedding for the query
    result = RubyLLM.embed(query_text)
    query_embedding = result.vectors

    # SQL query with softmin calculation 
    # score = SUM(exp(-beta * distance) * distance) / SUM(exp(-beta * distance))
    sql = <<-SQL
      WITH distances AS (
        SELECT
          tp.id,
          tp.ai_patent_detail_id,
          tp.principle_text,
          tp.embedding <=> ? AS distance
        FROM technical_principles tp
      )
      SELECT
        ai_patent_detail_id,
        ARRAY_AGG(principle_text ORDER BY distance ASC) AS principle_texts,
        ARRAY_AGG(distance ORDER BY distance ASC) AS distances,
        COUNT(*) AS principle_count,
        SUM(EXP(-? * distance) * distance) / NULLIF(SUM(EXP(-? * distance)), 0) AS softmin_score
      FROM distances
      GROUP BY ai_patent_detail_id
      ORDER BY softmin_score ASC
      LIMIT ?
    SQL

    # Execute and return results
    connection.exec_query(
      sanitize_sql_array([sql, query_embedding.to_s, beta, beta, limit])
    ).to_a.map do |row|
      # Parse PostgreSQL arrays (they come as strings like "{0.1,0.2,0.3}")
      distances_array = if row['distances'].is_a?(String)
                          row['distances'].gsub(/[{}]/, '').split(',').map(&:to_f)
                        elsif row['distances'].is_a?(Array)
                          row['distances'].map(&:to_f)
                        else
                          []
                        end

      principle_texts_array = if row['principle_texts'].is_a?(String)
                                # PostgreSQL array of strings
                                row['principle_texts'].scan(/"([^"]*)"/).flatten
                              elsif row['principle_texts'].is_a?(Array)
                                row['principle_texts']
                              else
                                []
                              end

      {
        ai_patent_detail_id: row['ai_patent_detail_id'],
        softmin_score: row['softmin_score'].to_f,
        principle_texts: principle_texts_array,
        distances: distances_array,
        principle_count: row['principle_count']
      }
    end
  }

  private

  def generate_embedding
    return if principle_text.blank?
    return if embedding.present?  # Skip if already has embedding

    result = RubyLLM.embed(principle_text)
    self.embedding = result.vectors
  rescue StandardError => e
    Rails.logger.error("Failed to generate embedding: #{e.message}")
    errors.add(:base, "Failed to generate embedding: #{e.message}")
    throw(:abort)
  end
end
