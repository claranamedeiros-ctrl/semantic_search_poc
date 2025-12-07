# frozen_string_literal: true

module AI
  module PatentClassifier
    class Service
      ERROR_MESSAGE = 'Failed to classify patent.'

      def initialize(user:, patent:, patent_detail:, parent_categories:)
        @user = user
        @patent = patent
        @patent_detail = patent_detail
        @parent_categories = parent_categories
      end

      def call
        response = call_llm

        if (parent_category = AI::PatentCategory.find_by(name: response[:category])).blank?
          Rails.logger.error { "LLM responded with incorrect category: #{response[:category]}" }
          return update_ai_patent_detail_with_error!
        end

        if (subcategory = parent_category.subcategories.find_by(name: response[:subcategory])).blank?
          Rails.logger.error { "LLM responded with incorrect subcategory: #{response[:subcategory]}" }
          return update_ai_patent_detail_with_error!
        end

        update_ai_patent_detail_data(
          parent_category, subcategory,
          response[:summary],
          response[:field_of_invention]&.capitalize,
          response[:technical_principles]
        )
      rescue StandardError => error
        Rails.logger.error { "Classification error: #{error.class}: #{error.message}" }
        update_ai_patent_detail_with_error!
      end

      private

      delegate :ai_patent_detail, to: :@patent

      def call_llm
        chat = RubyLLM.chat(model: 'gpt-4o')
                      .with_temperature(0.1)
                      .with_instructions(system_prompt)
                      .with_schema(Schema)
                      .with_tool(validation_tool)

        response = chat.ask(user_prompt)
        response.content.with_indifferent_access
      end

      def validation_tool
        @validation_tool ||= Tools::TaxonomyValidator.new
      end

      def system_prompt
        template_path = Rails.root.join('spec', 'fixtures', 'ai', 'patent_classifier', 'system.erb')
        ERB.new(File.read(template_path)).result(binding)
      end

      def user_prompt
        template_path = Rails.root.join('spec', 'fixtures', 'ai', 'patent_classifier', 'user.erb')
        context = user_prompt_context
        ERB.new(File.read(template_path)).result(binding)
      end

      def update_ai_patent_detail_data(parent_category, subcategory, summary, field_of_invention, technical_principles)
        ai_patent_detail.parent_category = parent_category
        ai_patent_detail.subcategory = subcategory
        ai_patent_detail.summary = summary
        ai_patent_detail.field_of_invention = field_of_invention
        ai_patent_detail.technical_principles = technical_principles || []
        ai_patent_detail.status = 'success'
        ai_patent_detail.save!
      end

      def update_ai_patent_detail_with_error!(error_message = ERROR_MESSAGE)
        ai_patent_detail.status = 'error'
        ai_patent_detail.status_message = error_message
        ai_patent_detail.parent_category = nil
        ai_patent_detail.subcategory = nil
        ai_patent_detail.field_of_invention = nil
        ai_patent_detail.save!
      end

      def user_prompt_context
        independent_claims = @patent_detail.independent_claims.first(5).pluck(:text).join("\n")

        {
          patent_id: @patent_detail.external_id,
          title: @patent_detail.title,
          independent_claims: independent_claims,
          description: @patent_detail.description,
          taxonomy: @parent_categories.map do |parent_category|
            {
              parent_category: parent_category.name,
              subcategories: parent_category.subcategories.map(&:name).sort.join(', ')
            }
          end
        }
      end
    end
  end
end
