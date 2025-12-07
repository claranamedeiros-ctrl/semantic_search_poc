# frozen_string_literal: true

module AI
  module PatentClassifier
    class Schema < RubyLLM::Schema
      array :technical_principles, description: 'The technical principles from the patent', of: :string
      string :primary_domain, description: 'Brief description of main technology domain'
      string :category, description: 'The category choice'
      string :category_reasoning, description: 'Why this category, based on primary principle and validation'
      string :subcategory, description: 'The subcategory choice'
      string :subcategory_reasoning, description: 'Why this subcategory matches the core innovation'
      string :field_of_invention, description: '1-7 words based on first independent claim mechanism'
      string :summary, description: 'Sentence 1 about what it is and does. Sentence 2 about key advantage.'

      object :confidence_scores do
        number :overall_classification_confidence, minimum: 0, maximum: 1
        number :category_confidence, minimum: 0, maximum: 1
        number :subcategory_confidence, minimum: 0, maximum: 1
      end
    end
  end
end
