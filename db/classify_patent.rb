#!/usr/bin/env ruby
# frozen_string_literal: true

# Classify a single patent to generate technical principles
# Usage: ./bin/poc runner db/classify_patent.rb [PATENT_ID]
#
# Example:
#   ./bin/poc runner db/classify_patent.rb US8117399B2

require 'benchmark'

patent_id = ARGV[0]

if patent_id.blank?
  puts "Usage: ./bin/poc runner db/classify_patent.rb [PATENT_ID]"
  puts ""
  puts "Available patents:"
  Patent.all.each do |p|
    status = p.ai_patent_detail&.status || 'unknown'
    principles_count = TechnicalPrinciple.where(ai_patent_detail: p.ai_patent_detail).count
    puts "  - #{p.external_id} (status: #{status}, principles: #{principles_count})"
  end
  exit 1
end

patent = Patent.find_by(external_id: patent_id)
if patent.nil?
  puts "Patent not found: #{patent_id}"
  puts ""
  puts "Available patents:"
  Patent.all.each { |p| puts "  - #{p.external_id}" }
  exit 1
end

user = User.first
if user.nil?
  puts "No user found. Please run db/import_patents.rb first."
  exit 1
end

patent_detail = patent.patent_details.first
if patent_detail.nil?
  puts "No patent details found for #{patent_id}"
  exit 1
end

puts "============================================================"
puts "CLASSIFYING PATENT: #{patent_id}"
puts "============================================================"
puts ""
puts "Title: #{patent_detail.title}"
puts "Description length: #{patent_detail.description&.length || 0} characters"
puts "Independent claims: #{patent.independent_claims.count}"
puts ""

# Run classification
puts "Starting classification with GPT..."
puts "(This may take 30-60 seconds)"
puts ""

parent_categories = AI::PatentCategory.parent_categories.includes(:subcategories)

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
    puts e.backtrace.first(5).join("\n")
    exit 1
  end
end

# Reload to get updated data
patent.reload
ai_detail = patent.ai_patent_detail

puts "============================================================"
puts "CLASSIFICATION RESULTS"
puts "============================================================"
puts ""
puts "Status: #{ai_detail.status}"
puts "Category: #{ai_detail.parent_category&.name || 'N/A'}"
puts "Subcategory: #{ai_detail.subcategory&.name || 'N/A'}"
puts "Field of Invention: #{ai_detail.field_of_invention || 'N/A'}"
puts ""
puts "Summary:"
puts "  #{ai_detail.summary || 'N/A'}"
puts ""

if ai_detail.technical_principles.present?
  puts "Technical Principles (#{ai_detail.technical_principles.size}):"
  ai_detail.technical_principles.each_with_index do |principle, idx|
    puts "  #{idx + 1}. #{principle}"
  end
  puts ""
end

# Check embeddings
principles_with_embeddings = TechnicalPrinciple.where(ai_patent_detail: ai_detail).count
puts "Embeddings generated: #{principles_with_embeddings}"
puts ""
puts "Classification time: #{classification_time.round(2)} seconds"
puts ""
puts "============================================================"
if ai_detail.status == 'success'
  puts "SUCCESS - Patent classified and embeddings generated!"
  puts ""
  puts "You can now test semantic search:"
  puts "  ./bin/poc runner db/semantic_search.rb \"your search query\""
else
  puts "ERROR - Classification failed: #{ai_detail.status_message}"
end
puts "============================================================"
