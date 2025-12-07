# frozen_string_literal: true

# == Schema Information
#
# Table name: independent_claims
#
#  id               :bigint           not null, primary key
#  number           :integer
#  text             :text
#  word_count       :integer
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  patent_id        :bigint           not null
#  patent_detail_id :bigint
#
class IndependentClaim < ApplicationRecord
  belongs_to :patent
  belongs_to :patent_detail, optional: true

  validates :patent_id, presence: true
end
