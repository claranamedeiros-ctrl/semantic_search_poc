# frozen_string_literal: true

# == Schema Information
#
# Table name: patent_details
#
#  id                :bigint           not null, primary key
#  abstract          :text
#  current_assignees :jsonb            default([])
#  data_source       :string
#  description       :text
#  external_id       :string
#  filling_date      :date
#  priority_date     :date
#  publication_date  :date
#  title             :string
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  patent_id         :bigint           not null
#
class PatentDetail < ApplicationRecord
  belongs_to :patent
  has_many :independent_claims, dependent: :destroy

  validates :patent_id, presence: true
end
