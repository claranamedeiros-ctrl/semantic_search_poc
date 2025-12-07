#!/usr/bin/env ruby
# frozen_string_literal: true

# Database Setup Script for Semantic Search POC
# Run this AFTER creating the database and enabling pgvector
#
# Prerequisites:
#   createdb atlantic_ips_poc
#   psql atlantic_ips_poc -c "CREATE EXTENSION IF NOT EXISTS vector;"
#
# Usage:
#   RAILS_ENV=poc bundle exec rails db:migrate
#   ./bin/poc runner semantic_search_poc/db/setup_database.rb

puts "=" * 70
puts "SEMANTIC SEARCH POC - DATABASE SETUP"
puts "=" * 70
puts ""

# Check pgvector extension
puts "Checking pgvector extension..."
result = ActiveRecord::Base.connection.execute("SELECT * FROM pg_extension WHERE extname = 'vector'")
if result.count > 0
  puts "  [OK] pgvector extension is enabled"
else
  puts "  [ERROR] pgvector extension not found!"
  puts ""
  puts "  Please run: psql atlantic_ips_poc -c \"CREATE EXTENSION IF NOT EXISTS vector;\""
  exit 1
end
puts ""

# Create categories if they don't exist
puts "Setting up patent categories..."
if AI::PatentCategory.count.zero?
  # Processor-related categories
  processors_cat = AI::PatentCategory.create!(name: 'Processors', default: true)
  AI::PatentCategory.create!(name: 'CPU', parent: processors_cat)
  AI::PatentCategory.create!(name: 'GPU', parent: processors_cat)
  AI::PatentCategory.create!(name: 'NPU', parent: processors_cat)
  AI::PatentCategory.create!(name: 'DSP', parent: processors_cat)
  AI::PatentCategory.create!(name: 'ASIC', parent: processors_cat)
  AI::PatentCategory.create!(name: 'FPGA', parent: processors_cat)
  AI::PatentCategory.create!(name: 'Emerging/Experimental Compute', parent: processors_cat)

  # Memory & Storage
  memory_cat = AI::PatentCategory.create!(name: 'Memory & Storage', default: false)
  AI::PatentCategory.create!(name: 'DRAM', parent: memory_cat)
  AI::PatentCategory.create!(name: 'SRAM', parent: memory_cat)
  AI::PatentCategory.create!(name: 'Flash/NAND', parent: memory_cat)
  AI::PatentCategory.create!(name: 'Cache', parent: memory_cat)
  AI::PatentCategory.create!(name: 'Storage Controllers', parent: memory_cat)

  # Telecommunications
  telecom_cat = AI::PatentCategory.create!(name: 'Telecommunications', default: false)
  AI::PatentCategory.create!(name: 'Wireless', parent: telecom_cat)
  AI::PatentCategory.create!(name: 'Optical Networks', parent: telecom_cat)
  AI::PatentCategory.create!(name: '5G/6G', parent: telecom_cat)
  AI::PatentCategory.create!(name: 'Modems', parent: telecom_cat)

  # Power Systems
  power_cat = AI::PatentCategory.create!(name: 'Power Systems', default: false)
  AI::PatentCategory.create!(name: 'Wireless Charging', parent: power_cat)
  AI::PatentCategory.create!(name: 'Power Management', parent: power_cat)
  AI::PatentCategory.create!(name: 'Battery', parent: power_cat)

  # Networks
  network_cat = AI::PatentCategory.create!(name: 'Networks', default: false)
  AI::PatentCategory.create!(name: 'CDN', parent: network_cat)
  AI::PatentCategory.create!(name: 'Routers/Switches', parent: network_cat)
  AI::PatentCategory.create!(name: 'Network Security', parent: network_cat)

  # Displays
  display_cat = AI::PatentCategory.create!(name: 'Displays', default: false)
  AI::PatentCategory.create!(name: 'LCD', parent: display_cat)
  AI::PatentCategory.create!(name: 'OLED', parent: display_cat)
  AI::PatentCategory.create!(name: 'Display Drivers', parent: display_cat)

  puts "  [OK] Created #{AI::PatentCategory.parent_categories.count} parent categories"
  puts "  [OK] Created #{AI::PatentCategory.subcategories.count} subcategories"
else
  puts "  [OK] Categories already exist (#{AI::PatentCategory.count} total)"
end
puts ""

# Create test user
puts "Setting up test user..."
user = User.find_or_create_by!(email: 'test@poc.com') do |u|
  u.password = 'password123'
  u.password_confirmation = 'password123'
  u.first_name = 'POC'
  u.last_name = 'User'
end
puts "  [OK] Test user: #{user.email}"
puts ""

# Summary
puts "=" * 70
puts "DATABASE SETUP COMPLETE"
puts "=" * 70
puts ""
puts "Summary:"
puts "  - Parent Categories: #{AI::PatentCategory.parent_categories.count}"
puts "  - Subcategories: #{AI::PatentCategory.subcategories.count}"
puts "  - Users: #{User.count}"
puts "  - Patents: #{Patent.count}"
puts "  - Embeddings: #{TechnicalPrinciple.count}"
puts ""
puts "Next steps:"
puts "  1. Import a patent:"
puts "     ./bin/poc runner semantic_search_poc/db/import_one_patent.rb"
puts ""
puts "  2. Run end-to-end test:"
puts "     ./bin/poc runner semantic_search_poc/db/end_to_end_test.rb"
puts ""
