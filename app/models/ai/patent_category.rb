# frozen_string_literal: true

# == Schema Information
#
# Table name: ai_patent_categories
#
#  id         :bigint           not null, primary key
#  default    :boolean          default(FALSE)
#  name       :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  parent_id  :bigint
#
module AI
  class PatentCategory < ApplicationRecord
    self.table_name = 'ai_patent_categories'

    belongs_to :parent, class_name: 'AI::PatentCategory', optional: true
    has_many :subcategories, class_name: 'AI::PatentCategory', foreign_key: :parent_id, dependent: :destroy
    has_many :ai_patent_details_as_parent, class_name: 'AI::PatentDetail', foreign_key: :parent_category_id
    has_many :ai_patent_details_as_subcategory, class_name: 'AI::PatentDetail', foreign_key: :subcategory_id

    validates :name, presence: true

    scope :parent_categories, -> { where(parent_id: nil) }
    scope :subcategories, -> { where.not(parent_id: nil) }
  end
end
