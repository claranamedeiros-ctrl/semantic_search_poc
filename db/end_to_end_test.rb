#!/usr/bin/env ruby
# frozen_string_literal: true

# Complete end-to-end test: classify patent and generate embeddings
# Usage: ./bin/poc runner semantic_search_poc/db/end_to_end_test.rb

require 'benchmark'

patent_id = 'US8117399B2'

puts "=" * 70
puts "END-TO-END TEST: #{patent_id}"
puts "=" * 70
puts ""

# 1. Get the patent
patent = Patent.find_by(external_id: patent_id)
if patent.nil?
  puts "Patent not found. Please run import_one_patent.rb first."
  exit 1
end

patent_detail = patent.patent_details.first
ai_detail = patent.ai_patent_detail

puts "Patent: #{patent.external_id}"
puts "Title: #{patent_detail.title}"
puts "Current status: #{ai_detail.status}"
puts ""

# 2. Get or create user
user = User.first
if user.nil?
  user = User.create!(
    email: 'test@poc.com',
    password: 'password123',
    password_confirmation: 'password123',
    first_name: 'POC',
    last_name: 'User'
  )
  puts "Created test user"
end

# 3. Skip if already classified with embeddings
existing_embeddings = TechnicalPrinciple.where(ai_patent_detail: ai_detail).count
if ai_detail.status == 'success' && existing_embeddings > 0
  puts "Patent already classified with #{existing_embeddings} embeddings."
  puts "Skipping to search test..."
else
  # Reset if needed
  if ai_detail.status != 'unclassified'
    ai_detail.update_columns(status: 'unclassified', technical_principles: [])
    TechnicalPrinciple.where(ai_patent_detail: ai_detail).delete_all
    puts "Reset patent to unclassified"
  end

  # 4. Classify the patent
  puts ""
  puts "-" * 70
  puts "STEP 1: CLASSIFICATION (calling GPT)"
  puts "-" * 70
  puts ""

  parent_categories = AI::PatentCategory.parent_categories.includes(:subcategories)

  classification_time = Benchmark.realtime do
    AI::PatentClassifier::Service.new(
      user: user,
      patent: patent,
      patent_detail: patent_detail,
      parent_categories: parent_categories
    ).call
  end

  # Reload
  ai_detail.reload

  puts "Status: #{ai_detail.status}"
  puts "Category: #{ai_detail.parent_category&.name}"
  puts "Subcategory: #{ai_detail.subcategory&.name}"
  puts "Field of Invention: #{ai_detail.field_of_invention}"
  puts "Classification time: #{classification_time.round(2)}s"
  puts ""

  if ai_detail.status != 'success'
    puts "Classification failed: #{ai_detail.status_message}"
    exit 1
  end

  puts "Technical Principles extracted (#{ai_detail.technical_principles.size}):"
  ai_detail.technical_principles.each_with_index do |p, i|
    puts "  #{i + 1}. #{p}"
  end
  puts ""

  # 5. Generate embeddings
  puts "-" * 70
  puts "STEP 2: EMBEDDING GENERATION (calling OpenAI)"
  puts "-" * 70
  puts ""

  embedding_time = Benchmark.realtime do
    ai_detail.technical_principles.each_with_index do |principle_text, idx|
      print "  #{idx + 1}. Embedding: #{principle_text[0..40]}... "
      TechnicalPrinciple.create!(
        ai_patent_detail: ai_detail,
        principle_text: principle_text
      )
      puts "OK"
    end
  end

  puts ""
  puts "Embedding time: #{embedding_time.round(2)}s"
  puts "Total embeddings: #{TechnicalPrinciple.where(ai_patent_detail: ai_detail).count}"
end

# 6. Test semantic search
puts ""
puts "-" * 70
puts "STEP 3: SEMANTIC SEARCH TEST"
puts "-" * 70
puts ""

query = "processor cache coherency"
puts "Query: \"#{query}\""
puts ""

search_time = Benchmark.realtime do
  @results = TechnicalPrinciple.search_with_softmin(query, beta: 5.0, limit: 5)
end

puts "Search time: #{(search_time * 1000).round(2)}ms"
puts "Results: #{@results.size} patents found"
puts ""

@results.each_with_index do |result, idx|
  detail = AI::PatentDetail.find(result[:ai_patent_detail_id])
  patent = detail&.patent

  puts "#{idx + 1}. #{patent&.external_id || 'Unknown'}"
  puts "   Softmin Score: #{result[:softmin_score].round(4)}"
  puts "   Semantic Score: #{((1 - result[:softmin_score]) * 100).round(1)}%"
  puts "   Top principle: #{result[:principle_texts].first[0..60]}..."
  puts ""
end

# Check if our patent is in results
our_patent_result = @results.find { |r| AI::PatentDetail.find(r[:ai_patent_detail_id]).patent.external_id == patent_id }

puts "=" * 70
if our_patent_result
  puts "SUCCESS: #{patent_id} found in search results!"
  puts "  Rank: #{@results.index(our_patent_result) + 1}"
  puts "  Score: #{((1 - our_patent_result[:softmin_score]) * 100).round(1)}%"
else
  puts "NOTE: #{patent_id} not in top 5 results for this query"
end
puts "=" * 70
puts ""
puts "END-TO-END TEST COMPLETE"
puts ""
