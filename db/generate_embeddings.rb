#!/usr/bin/env ruby
# frozen_string_literal: true

# Generate embeddings for a classified patent
# Usage: ./bin/poc runner semantic_search_poc/db/generate_embeddings.rb

patent_id = 'US8117399B2'

puts "=" * 60
puts "GENERATING EMBEDDINGS FOR: #{patent_id}"
puts "=" * 60
puts ""

patent = Patent.find_by(external_id: patent_id)
if patent.nil?
  puts "Patent not found"
  exit 1
end

ai_detail = patent.ai_patent_detail
if ai_detail.nil? || ai_detail.status != 'success'
  puts "Patent not classified yet. Please run run_classification.rb first."
  exit 1
end

puts "Status: #{ai_detail.status}"
puts "Technical Principles: #{ai_detail.technical_principles.size}"
puts ""

# Clear existing embeddings
existing = TechnicalPrinciple.where(ai_patent_detail: ai_detail).count
if existing > 0
  puts "Deleting #{existing} existing TechnicalPrinciple records..."
  TechnicalPrinciple.where(ai_patent_detail: ai_detail).delete_all
end

puts "Creating TechnicalPrinciple records with embeddings..."
puts "(This calls OpenAI for each principle)"
puts ""

require 'benchmark'

total_time = Benchmark.realtime do
  ai_detail.technical_principles.each_with_index do |principle_text, idx|
    print "  #{idx + 1}. #{principle_text[0..50]}... "

    principle = TechnicalPrinciple.create!(
      ai_patent_detail: ai_detail,
      principle_text: principle_text
    )

    puts "OK (embedding: #{principle.embedding.present?})"
  end
end

puts ""
puts "=" * 60
puts "EMBEDDINGS GENERATED"
puts "=" * 60
puts ""
puts "Total time: #{total_time.round(2)} seconds"
puts "Embeddings in DB: #{TechnicalPrinciple.where(ai_patent_detail: ai_detail).count}"
puts ""
puts "Test semantic search:"
puts "  ./bin/poc runner db/streamlit_search.rb \"processor cache coherency\" 5"
puts ""
