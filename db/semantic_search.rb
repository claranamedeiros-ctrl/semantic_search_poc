#!/usr/bin/env ruby
# frozen_string_literal: true

# Semantic search with softmin scoring
# Usage: ./bin/poc runner db/semantic_search.rb "your query" [limit] [beta]
#
# Arguments:
#   query: Search query string (required)
#   limit: Max results (default: 20)
#   beta: Softmin beta parameter (default: 5.0)
#
# Examples:
#   ./bin/poc runner db/semantic_search.rb "processor cache coherency"
#   ./bin/poc runner db/semantic_search.rb "cache memory access" 10
#   ./bin/poc runner db/semantic_search.rb "SIMD processing" 10 7.0

require 'json'
require 'benchmark'

query = ARGV[0]
limit = (ARGV[1] || 20).to_i
beta = (ARGV[2] || 5.0).to_f

if query.blank?
  puts "Usage: ./bin/poc runner db/semantic_search.rb \"query\" [limit] [beta]"
  puts ""
  puts "Arguments:"
  puts "  query  - Search query string (required)"
  puts "  limit  - Max results to return (default: 20)"
  puts "  beta   - Softmin weight parameter (default: 5.0)"
  puts ""
  puts "Examples:"
  puts "  ./bin/poc runner db/semantic_search.rb \"processor cache coherency\""
  puts "  ./bin/poc runner db/semantic_search.rb \"cache memory\" 10 7.0"
  exit 1
end

# Check if we have any embeddings
embedding_count = TechnicalPrinciple.count
if embedding_count == 0
  puts "No embeddings found in database!"
  puts ""
  puts "Please classify at least one patent first:"
  puts "  ./bin/poc runner db/classify_patent.rb US8117399B2"
  exit 1
end

puts "============================================================"
puts "SEMANTIC SEARCH"
puts "============================================================"
puts ""
puts "Query: #{query}"
puts "Parameters: limit=#{limit}, beta=#{beta}"
puts "Database: #{embedding_count} technical principle embeddings"
puts ""

timing = {}

begin
  # Generate query embedding
  puts "Generating query embedding..."
  timing[:embedding] = Benchmark.realtime do
    @query_embedding_result = RubyLLM.embed(query)
  end
  puts "  Done in #{(timing[:embedding] * 1000).round(2)}ms"

  # Run softmin search
  puts "Running softmin search..."
  timing[:search] = Benchmark.realtime do
    @search_results = TechnicalPrinciple.search_with_softmin(query, beta: beta, limit: limit)
  end
  puts "  Done in #{(timing[:search] * 1000).round(2)}ms"

  timing[:total] = timing[:embedding] + timing[:search]

  puts ""
  puts "============================================================"
  puts "RESULTS (#{@search_results.size} patents found)"
  puts "============================================================"

  if @search_results.empty?
    puts ""
    puts "No results found for: \"#{query}\""
    puts ""
    puts "Try a different query or classify more patents."
    exit 0
  end

  @search_results.each_with_index do |result, idx|
    detail = AI::PatentDetail.find(result[:ai_patent_detail_id])
    next unless detail&.patent

    patent = detail.patent
    patent_detail = patent.patent_details.first

    # Convert softmin score to semantic score percentage
    semantic_score = ((1 - result[:softmin_score]) * 100).round(2)

    puts ""
    puts "#{idx + 1}. #{patent.external_id}"
    puts "   Title: #{patent_detail&.title || 'No title'}"
    puts "   Category: #{detail.parent_category&.name || 'Unknown'} > #{detail.subcategory&.name || 'Unknown'}"
    puts "   Semantic Score: #{semantic_score}%"
    puts "   Softmin Score: #{result[:softmin_score].round(4)}"
    puts ""

    # Show top 3 matched principles
    puts "   Matched Principles (#{result[:principle_count]} total):"
    result[:principle_texts].first(3).each_with_index do |text, i|
      distance = result[:distances][i]
      similarity = ((1 - distance) * 100).round(1)
      truncated = text.length > 80 ? "#{text[0..80]}..." : text
      puts "     #{i + 1}. [#{similarity}%] #{truncated}"
    end
  end

  puts ""
  puts "============================================================"
  puts "TIMING SUMMARY"
  puts "============================================================"
  puts "  Embedding generation: #{(timing[:embedding] * 1000).round(2)}ms"
  puts "  Softmin search: #{(timing[:search] * 1000).round(2)}ms"
  puts "  Total: #{(timing[:total] * 1000).round(2)}ms"
  puts "============================================================"

  # Output JSON if requested
  if ENV['JSON_OUTPUT']
    output = {
      query: query,
      beta: beta,
      limit: limit,
      total_results: @search_results.size,
      timing: {
        embedding_ms: (timing[:embedding] * 1000).round(2),
        search_ms: (timing[:search] * 1000).round(2),
        total_ms: (timing[:total] * 1000).round(2)
      },
      results: @search_results.map do |result|
        detail = AI::PatentDetail.find(result[:ai_patent_detail_id])
        patent = detail&.patent
        patent_detail = patent&.patent_details&.first

        {
          patent_id: patent&.external_id,
          title: patent_detail&.title || 'No title',
          category: detail&.parent_category&.name || 'Unknown',
          subcategory: detail&.subcategory&.name || 'Unknown',
          semantic_score: ((1 - result[:softmin_score]) * 100).round(2),
          softmin_score: result[:softmin_score].round(4),
          matched_principles: result[:principle_texts],
          matched_count: result[:principle_count]
        }
      end
    }
    puts ""
    puts "JSON Output:"
    puts output.to_json

    # Save output to file
    require 'fileutils'
    folder = File.expand_path('../tmp/semantic_search_results', __dir__)
    FileUtils.mkdir_p(folder)
    timestamp = Time.now.strftime('%Y%m%d_%H%M%S')
    safe_query = query.gsub(/[^a-zA-Z0-9_-]/, '_')[0..40]
    filename = "search_#{safe_query}_#{timestamp}.json"
    filepath = File.join(folder, filename)
    File.write(filepath, output.to_json)
    puts "\nSaved JSON output to: #{filepath}"
  end

rescue StandardError => e
  puts ""
  puts "ERROR: #{e.message}"
  puts e.backtrace.first(5).join("\n")
  exit 1
end
