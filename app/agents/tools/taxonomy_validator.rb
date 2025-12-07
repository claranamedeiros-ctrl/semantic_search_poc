# frozen_string_literal: true

module Tools
  class TaxonomyValidator < RubyLLM::Tool
    ClassificationResult = Struct.new(
      :valid, :category_exists, :subcategory_exists, :subcategory_exists_in_category,
      :category, :subcategory, :alternative_categories, :suggestion, :classification_complete
    ) do
      def to_json(*)
        to_h.to_json(*)
      end
    end

    class ResultFactory
      class << self
        def valid_result(category:, subcategory:)
          ClassificationResult.new(
            valid: true,
            category_exists: true,
            subcategory_exists: true,
            subcategory_exists_in_category: true,
            category: category.name,
            subcategory: subcategory.name,
            classification_complete: true
          ).to_json
        end

        def invalid_parent_combination(category:, candidate_subcategories:)
          ClassificationResult.new(
            valid: false,
            category_exists: true,
            subcategory_exists: true,
            subcategory_exists_in_category: false,
            category: category.name,
            classification_complete: false,
            alternative_categories: candidate_subcategories,
            suggestion: "The subcategory exists but not under category '#{category.name}'." \
                        "Available parent categories: #{candidate_subcategories.join(', ')}"
          ).to_json
        end

        def not_found_parent_category(category:, candidate_subcategories:)
          ClassificationResult.new(
            valid: false,
            category_exists: false,
            subcategory_exists: true,
            subcategory_exists_in_category: false,
            category: category,
            classification_complete: false,
            alternative_categories: candidate_subcategories,
            suggestion: "Category '#{category}' not found. Available parent categories for this subcategory:" \
                        "#{candidate_subcategories.join(', ')}"
          ).to_json
        end

        def not_found_subcategory(category:, subcategory:)
          ClassificationResult.new(
            valid: false,
            category_exists: false,
            subcategory_exists: false,
            subcategory_exists_in_category: false,
            category: category,
            subcategory: subcategory,
            classification_complete: false,
            suggestion: "Subcategory '#{subcategory}' not found in the database"
          ).to_json
        end
      end
    end

    description 'Validate category-subcategory combinations and complete classification when valid'

    param :category, desc: 'Category to validate', type: :string, required: true

    param :subcategory, desc: 'Subcategory to validate', type: :string, required: true

    def initialize
      super
      @candidate_subcategories = []
      @cached_response = nil
    end

    def execute(category:, subcategory:)
      if @cached_response.present?
        Rails.logger.info { 'TaxonomyValidator tool call already completed but still being called' }
        return @cached_response
      end

      # First call: find and lock candidate subcategories
      if @candidate_subcategories.blank?
        @candidate_subcategories = AI::PatentCategory.includes(:parent).where(name: subcategory)
      end

      # If no subcategories exists, return not found message
      return subcategory_not_found_result(category, subcategory) if @candidate_subcategories.blank?

      parent_category = AI::PatentCategory.parent_categories.find_by(name: category)
      return parent_category_not_found_result(category) if parent_category.blank?

      matching_subcat = find_matching_subcategory(parent_category)
      return invalid_parent_combination_result(parent_category) if matching_subcat.blank?

      @cached_response = valid_classification_result(parent_category, matching_subcat)
    end

    private

    def subcategory_not_found_result(category, subcategory)
      ResultFactory.not_found_subcategory(category: category, subcategory: subcategory)
    end

    def parent_category_not_found_result(category)
      ResultFactory.not_found_parent_category(
        category: category,
        candidate_subcategories: candidate_subcategories_names
      )
    end

    def find_matching_subcategory(parent_category)
      @candidate_subcategories.find { |sub_cat| sub_cat.parent_id == parent_category.id }
    end

    def valid_classification_result(parent_category, matching_subcat)
      ResultFactory.valid_result(category: parent_category, subcategory: matching_subcat)
    end

    def invalid_parent_combination_result(parent_category)
      ResultFactory.invalid_parent_combination(
        category: parent_category,
        candidate_subcategories: candidate_subcategories_names
      )
    end

    def candidate_subcategories_names
      @candidate_subcategories_names ||= @candidate_subcategories.filter_map { |subcat| subcat.parent&.name }.uniq
    end
  end
end
