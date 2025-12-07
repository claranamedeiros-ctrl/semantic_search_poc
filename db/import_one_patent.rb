#!/usr/bin/env ruby
# frozen_string_literal: true

# Import ONE patent from the semantic_search_poc/patents folder
# Usage: ./bin/poc runner semantic_search_poc/db/import_one_patent.rb

require 'json'

# Load patent JSON from POC folder
file_path = Rails.root.join('patents', 'US8117399B2.json')
data = JSON.parse(File.read(file_path))
patent_id = data['patent_id']

puts "=" * 60
puts "IMPORTING PATENT: #{patent_id}"
puts "=" * 60
puts ""

# Check if already exists
if Patent.exists?(external_id: patent_id)
  puts "Patent #{patent_id} already exists, skipping import"
  exit 0
end

# Create patent
patent = Patent.create!(external_id: patent_id)
puts "Created Patent record: #{patent.id}"

# Create patent detail
patent_detail = PatentDetail.create!(
  patent: patent,
  data_source: 'local_json',
  external_id: patent_id,
  title: data['title'],
  abstract: data['abstract'],
  description: data['description'],
  filling_date: data['priority_date'],
  priority_date: data['priority_date'],
  publication_date: data['publication_date'],
  current_assignees: data['current_assignees'] ? [data['current_assignees']].flatten : []
)
puts "Created PatentDetail record: #{patent_detail.id}"
puts "  Title: #{patent_detail.title}"

# Create independent claims
claims_created = 0
if data['claims']
  data['claims'].select { |c| c['independent'] }.each do |claim|
    claim_text = claim['text'] || ''
    IndependentClaim.create!(
      patent: patent,
      patent_detail: patent_detail,
      number: claim['number'].to_i,
      text: claim_text,
      word_count: claim_text.split.size
    )
    claims_created += 1
  end
end
puts "Created #{claims_created} IndependentClaim records"

# Create AI patent detail
ai_detail = AI::PatentDetail.create!(
  patent: patent,
  status: :unclassified
)
puts "Created AI::PatentDetail (status: unclassified)"

puts ""
puts "=" * 60
puts "IMPORT COMPLETE"
puts "=" * 60
puts ""
puts "Next step: Classify the patent"
puts "  ./bin/poc runner semantic_search_poc/db/run_classification.rb"
puts ""
