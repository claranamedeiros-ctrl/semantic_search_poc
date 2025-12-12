# frozen_string_literal: true

# This script evaluates semantic search results against ground truth.
# It reads ground_truth.csv, runs each query, and compares the retrieved patents to the expected ones.
# Results are saved to tmp/semantic_search_eval/ with details for each query.

require 'csv'
require 'json'
require 'fileutils'

GROUND_TRUTH_PATH = File.expand_path('../ground_truth.csv', __dir__)
RESULTS_DIR = File.expand_path('../tmp/semantic_search_eval', __dir__)
SEARCH_SCRIPT = File.expand_path('../db/semantic_search.rb', __dir__)

FileUtils.mkdir_p(RESULTS_DIR)

# Read ground truth CSV
rows = CSV.read(GROUND_TRUTH_PATH, headers: true)

rows.each_with_index do |row, idx|
  query = row[0]
  expected_patents = row.fields[1..-1].compact.reject(&:empty?)
  next if query.nil? || expected_patents.empty?

  puts "[#{idx + 1}/#{rows.size}] Query: #{query}"

  # Run semantic search and capture JSON output
  timestamp = Time.now.strftime('%Y%m%d_%H%M%S')
  safe_query = query.gsub(/[^a-zA-Z0-9_-]/, '_')[0..40]
  json_path = File.join(RESULTS_DIR, "search_#{safe_query}_#{timestamp}.json")

  # Run the search script with JSON_OUTPUT=1
  cmd = "JSON_OUTPUT=1 RAILS_ENV=poc bin/rails runner #{SEARCH_SCRIPT} \"#{query}\" > #{json_path}"
  system(cmd)

  # Parse the JSON output
  json = nil
  File.open(json_path) do |f|
    while (line = f.gets)
      if line.strip.start_with?('{')
        json = JSON.parse(line) rescue nil
        break if json
      end
    end
  end
  unless json
    puts "  ERROR: No JSON output for query."
    next
  end

  # Evaluate results
  found = {}
  json['results'].each_with_index do |result, pos|
    patent_id = result['patent_id']
    found[patent_id] = {
      position: pos + 1,
      semantic_score: result['semantic_score'],
      softmin_score: result['softmin_score']
    }
  end

  eval_results = expected_patents.map do |patent|
    {
      patent_id: patent,
      found: found.key?(patent),
      position: found[patent]&.dig(:position),
      semantic_score: found[patent]&.dig(:semantic_score),
      softmin_score: found[patent]&.dig(:softmin_score)
    }
  end

  # Save evaluation
  eval_path = File.join(RESULTS_DIR, "eval_#{safe_query}_#{timestamp}.json")
  File.write(eval_path, JSON.pretty_generate({
    query: query,
    expected_patents: expected_patents,
    results: json['results'],
    evaluation: eval_results
  }))
  puts "  Saved evaluation to #{eval_path}"
end

puts "\nAll queries evaluated. Results in #{RESULTS_DIR}"
