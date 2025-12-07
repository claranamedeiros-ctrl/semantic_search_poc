# frozen_string_literal: true

# == Schema Information
#
# Table name: patents
#
#  id          :bigint           not null, primary key
#  external_id :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
class Patent < ApplicationRecord
  has_many :patent_details, dependent: :destroy
  has_many :independent_claims, dependent: :destroy
  has_one :ai_patent_detail, class_name: 'AI::PatentDetail', dependent: :destroy

  validates :external_id, presence: true, uniqueness: true
end
