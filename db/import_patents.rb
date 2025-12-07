#!/usr/bin/env ruby
# frozen_string_literal: true

# Import patents from patents/*.json files
# Usage: ./bin/poc runner db/import_patents.rb

puts "Importing patents from patents/ folder..."
puts ""

# Clear existing data (for clean POC runs)
puts "Clearing existing data..."
TechnicalPrinciple.delete_all if defined?(TechnicalPrinciple) && TechnicalPrinciple.table_exists?
AI::PatentDetail.delete_all if AI::PatentDetail.table_exists?
IndependentClaim.delete_all if IndependentClaim.table_exists?
PatentDetail.delete_all if PatentDetail.table_exists?
Patent.delete_all if Patent.table_exists?

# Clear users (keeping it simple for POC)
User.delete_all if User.table_exists?

# Create categories if they don't exist
puts "Setting up categories..."
if AI::PatentCategory.count.zero?
  # Processor-related categories (for cache coherency patents)
  processors_cat = AI::PatentCategory.create!(name: 'Processors', default: true)
  AI::PatentCategory.create!(name: 'CPU', parent: processors_cat)
  AI::PatentCategory.create!(name: 'GPU', parent: processors_cat)
  AI::PatentCategory.create!(name: 'Cache Memory', parent: processors_cat)
  AI::PatentCategory.create!(name: 'NPU', parent: processors_cat)
  AI::PatentCategory.create!(name: 'DSP', parent: processors_cat)

  telecom_cat = AI::PatentCategory.create!(name: 'Telecommunications', default: false)
  AI::PatentCategory.create!(name: 'Wireless', parent: telecom_cat)
  AI::PatentCategory.create!(name: 'Optical Networks', parent: telecom_cat)
  AI::PatentCategory.create!(name: '5G', parent: telecom_cat)

  memory_cat = AI::PatentCategory.create!(name: 'Memory & Storage', default: false)
  AI::PatentCategory.create!(name: 'Cache', parent: memory_cat)
  AI::PatentCategory.create!(name: 'Compression', parent: memory_cat)

  power_cat = AI::PatentCategory.create!(name: 'Power Systems', default: false)
  AI::PatentCategory.create!(name: 'Wireless Charging', parent: power_cat)
  AI::PatentCategory.create!(name: 'Power Management', parent: power_cat)

  network_cat = AI::PatentCategory.create!(name: 'Networks', default: false)
  AI::PatentCategory.create!(name: 'CDN', parent: network_cat)
  AI::PatentCategory.create!(name: 'Content Delivery', parent: network_cat)

  puts "Created categories"
end

# Create or find test user
puts "Setting up test user..."
user = User.find_or_create_by!(email: 'test@poc.com') do |u|
  u.password = 'password123'
  u.password_confirmation = 'password123'
  u.first_name = 'POC'
  u.last_name = 'User'
end
puts "Test user ready: #{user.email}"

# Get all JSON files from the semantic_search_poc/patents folder
poc_patents_dir = Rails.root.join('semantic_search_poc', 'patents')
main_patents_dir = Rails.root.join('app', 'patents')

# Try POC folder first, fall back to main app/patents folder
if Dir.exist?(poc_patents_dir) && Dir.glob(File.join(poc_patents_dir, '*.json')).any?
  patent_files = Dir.glob(File.join(poc_patents_dir, '*.json'))
  puts "Using patents from: #{poc_patents_dir}"
elsif Dir.exist?(main_patents_dir)
  patent_files = Dir.glob(File.join(main_patents_dir, '*.json'))
  puts "Using patents from: #{main_patents_dir}"
else
  patent_files = []
end

if patent_files.empty?
  puts "No JSON files found in patents/"
  puts "Please copy at least one patent JSON file to the patents/ folder"
  exit 1
end

puts ""
puts "Found #{patent_files.size} patent files"
puts ""

# Import each patent
patent_files.each_with_index do |file_path, index|
  begin
    data = JSON.parse(File.read(file_path))
    patent_id = data['patent_id']

    puts "[#{index + 1}/#{patent_files.size}] Importing #{patent_id}..."

    # Create patent
    patent = Patent.create!(external_id: patent_id)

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

    # Create independent claims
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
      end
    end

    # Create AI patent detail (unclassified - needs classification to get technical principles)
    AI::PatentDetail.create!(
      patent: patent,
      status: 'unclassified'
    )

  rescue StandardError => e
    puts "  Error importing #{File.basename(file_path)}: #{e.message}"
    next
  end
end

puts ""
puts "============================================================"
puts "Import complete!"
puts "============================================================"
puts ""
puts "Summary:"
puts "  - Users: #{User.count}"
puts "  - Parent Categories: #{AI::PatentCategory.parent_categories.count}"
puts "  - Subcategories: #{AI::PatentCategory.subcategories.count}"
puts "  - Patents: #{Patent.count}"
puts "  - Patent Details: #{PatentDetail.count}"
puts "  - Independent Claims: #{IndependentClaim.count}"
puts "  - AI Classifications: #{AI::PatentDetail.count} (all need classification)"
puts ""
puts "Login credentials:"
puts "  Email: #{user.email}"
puts "  Password: password123"
puts ""
puts "Next steps:"
puts "  1. Classify the patents to generate technical principles (see DOCUMENTATION.md)"
puts ""
