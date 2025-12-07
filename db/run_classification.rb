#!/usr/bin/env ruby
# frozen_string_literal: true

# Classify US8117399B2 and generate technical principles + embeddings
# Usage: ./bin/poc runner semantic_search_poc/db/run_classification.rb

require 'benchmark'

patent_id = 'US8117399B2'

puts "=" * 60
puts "CLASSIFYING PATENT: #{patent_id}"
puts "=" * 60
puts ""

patent = Patent.find_by(external_id: patent_id)
if patent.nil?
  puts "Patent not found: #{patent_id}"
  puts "Please run import_one_patent.rb first"
  exit 1
end

user = User.first
if user.nil?
  puts "No user found. Creating test user..."
  user = User.create!(
    email: 'test@poc.com',
    password: 'password123',
    password_confirmation: 'password123',
    first_name: 'POC',
    last_name: 'User'
  )
end

patent_detail = patent.patent_details.first
if patent_detail.nil?
  puts "No patent details found for #{patent_id}"
  exit 1
end

ai_detail = patent.ai_patent_detail
if ai_detail.nil?
  puts "No AI patent detail found, creating one..."
  ai_detail = AI::PatentDetail.create!(patent: patent, status: :unclassified)
end

puts "Title: #{patent_detail.title}"
puts "Description length: #{patent_detail.description&.length || 0} characters"
puts "Independent claims: #{patent.independent_claims.count}"
puts "Current status: #{ai_detail.status}"
puts ""

if ai_detail.status == 'success'
  puts "Patent already classified!"
  puts "Category: #{ai_detail.parent_category&.name}"
  puts "Subcategory: #{ai_detail.subcategory&.name}"
  puts "Technical Principles: #{ai_detail.technical_principles&.size}"
  puts ""
  puts "Embeddings in DB: #{TechnicalPrinciple.where(ai_patent_detail: ai_detail).count}"
  exit 0
end

# Get categories
parent_categories = AI::PatentCategory.parent_categories.includes(:subcategories)
if parent_categories.empty?
  puts "No categories found! Please seed categories first."
  exit 1
end

puts "Starting classification with GPT..."
puts "(This may take 30-60 seconds)"
puts ""

classification_time = Benchmark.realtime do
  begin
    AI::PatentClassifier::Service.new(
      user: user,
      patent: patent,
      patent_detail: patent_detail,
      parent_categories: parent_categories
    ).call
  rescue StandardError => e
    puts "Classification error: #{e.message}"
    puts e.backtrace.first(10).join("\n")
    exit 1
  end
end

# Reload to get updated data
patent.reload
ai_detail = patent.ai_patent_detail

puts "=" * 60
puts "CLASSIFICATION RESULTS"
puts "=" * 60
puts ""
puts "Status: #{ai_detail.status}"

if ai_detail.status == 'success'
  puts "Category: #{ai_detail.parent_category&.name}"
  puts "Subcategory: #{ai_detail.subcategory&.name}"
  puts "Field of Invention: #{ai_detail.field_of_invention}"
  puts ""
  puts "Summary:"
  puts "  #{ai_detail.summary}"
  puts ""

  if ai_detail.technical_principles.present?
    puts "Technical Principles (#{ai_detail.technical_principles.size}):"
    ai_detail.technical_principles.each_with_index do |principle, idx|
      puts "  #{idx + 1}. #{principle}"
    end
    puts ""
  end

  # Check embeddings
  principles_count = TechnicalPrinciple.where(ai_patent_detail: ai_detail).count
  puts "Embeddings generated: #{principles_count}"
  puts ""
  puts "Classification time: #{classification_time.round(2)} seconds"
  puts ""
  puts "=" * 60
  puts "SUCCESS - Patent classified and embeddings generated!"
  puts "=" * 60
  puts ""
  puts "Test semantic search:"
  puts "  ./bin/poc runner db/streamlit_search.rb \"processor cache coherency\" 5"
else
  puts "Error message: #{ai_detail.status_message}"
  puts ""
  puts "=" * 60
  puts "ERROR - Classification failed"
  puts "=" * 60
end
