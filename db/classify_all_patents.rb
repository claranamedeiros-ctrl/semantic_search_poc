# frozen_string_literal: true

# This script runs classify_patent.rb for each patent in the database.
# Usage: bin/rails runner db/classify_all_patents.rb

patent_ids = Patent.pluck(:external_id)

if patent_ids.empty?
	puts 'No patents found in the database.'
	exit 1
end

puts "Classifying \\#{patent_ids.size} patents..."

success_count = 0
fail_count = 0

patent_ids.each_with_index do |patent_id, idx|
	puts "\\n[\\#{idx + 1}/\\#{patent_ids.size}] Classifying patent: \\#{patent_id}"
	cmd = "bin/rails runner db/classify_patent.rb \\#{patent_id}"
	result = system(cmd)
	if result
		success_count += 1
	else
		fail_count += 1
		puts "Failed to classify patent: \\#{patent_id}"
	end
end

puts "\\nDone. Success: \\#{success_count}, Failed: \\#{fail_count}"
