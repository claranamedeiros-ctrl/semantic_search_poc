# Atlantic IP - AI System Architecture

This document provides a comprehensive explanation of how the AI infrastructure, data engineering, and results integrate in the Atlantic IP system. It is written for developers who may be new to the codebase.

---

## Table of Contents

1. [System Overview](#1-system-overview)
2. [Database Architecture](#2-database-architecture)
3. [The Agent Settings System](#3-the-agent-settings-system)
4. [The Chat and Message Persistence System](#4-the-chat-and-message-persistence-system)
5. [The Tool System](#5-the-tool-system)
6. [Patent Classification Flow](#6-patent-classification-flow)
7. [RubyLLM Integration](#7-rubyllm-integration)
8. [Technical Principles and Embeddings](#8-technical-principles-and-embeddings)
9. [The Validity Analysis System](#9-the-validity-analysis-system)
10. [The Infringement Analysis System](#10-the-infringement-analysis-system)
11. [Key Design Patterns](#11-key-design-patterns)
12. [File Reference](#12-file-reference)

---

## 1. System Overview

Atlantic IP uses AI to perform three major operations on patents:

1. **Patent Classification**: Categorizes patents into a taxonomy and extracts technical principles
2. **Validity Analysis**: Evaluates patent eligibility under the Alice framework
3. **Infringement Analysis**: Compares patents against products to detect potential infringement

Each system follows the same architectural pattern:

```
User Request
     |
     v
+------------------+
|  Agent Setting   |  <-- Stores prompts and model configuration
+------------------+
     |
     v
+------------------+
|     Service      |  <-- Orchestrates the AI call
+------------------+
     |
     v
+------------------+
|      Chat        |  <-- Persists the conversation
+------------------+
     |
     v
+------------------+
|       LLM        |  <-- GPT-4o, etc.
+------------------+
     |
     v
+------------------+
|    Messages      |  <-- Each request/response saved
+------------------+
     |
     v
+------------------+
|   Tool Calls     |  <-- Tool invocations saved
+------------------+
     |
     v
+------------------+
|     Result       |  <-- Stored in domain-specific table
+------------------+
```

---

## 2. Database Architecture

### 2.1 Core Tables Hierarchy

The AI system uses a layered database design. Understanding the relationships is critical.

```
ai_agent_settings (base table, uses Single Table Inheritance)
     |
     +-- ai_patent_classifier_agent_settings (type column)
     +-- ai_validity_analysis_agent_settings (type column)
     +-- ai_infringement_*_agent_settings (type column)

ai_patent_details
     |
     +-- belongs_to: patent
     +-- belongs_to: parent_category (ai_patent_categories)
     +-- belongs_to: subcategory (ai_patent_categories)
     +-- has_one: chat (ai_patent_classifier_chats)
     +-- has_many: technical_principle_records

ai_patent_classifier_chats
     |
     +-- belongs_to: user
     +-- belongs_to: ai_patent_detail
     +-- belongs_to: ai_agent_setting
     +-- has_many: messages (ai_patent_classifier_messages)

ai_patent_classifier_messages
     |
     +-- belongs_to: chat
     +-- has_many: tool_calls (ai_patent_classifier_tool_calls)

ai_patent_classifier_tool_calls
     |
     +-- belongs_to: message
```

### 2.2 The ai_agent_settings Table

This table stores the configuration for each AI agent. It uses Single Table Inheritance (STI), meaning multiple agent types share one table but are distinguished by a `type` column.

**Columns:**

| Column | Type | Description |
|--------|------|-------------|
| id | bigint | Primary key |
| type | string | STI discriminator (e.g., "AI::PatentClassifier::AgentSetting") |
| system_prompt_template | text | The system prompt sent to the LLM |
| user_prompt_template | text | The user prompt template (ERB format) |
| model_id | string | Which LLM to use (e.g., "gpt-4o") |
| active | boolean | Whether this setting is currently active |
| default | boolean | Whether this is the default setting |
| created_at | datetime | When created |
| updated_at | datetime | When last modified |

**Example data:**

```
id: 1
type: "AI::PatentClassifier::AgentSetting"
system_prompt_template: "You are a patent classification expert..."
user_prompt_template: "<patent_content>...</patent_content>"
model_id: "gpt-4o"
active: true
default: true
```

**Why this design?**

The agent settings are stored in the database (not in code) so that:

1. Prompts can be updated without deploying new code
2. Model selection can be changed at runtime
3. Multiple versions of settings can exist (only one active)
4. A/B testing of different prompts is possible

### 2.3 The ai_patent_categories Table

This table stores the taxonomy hierarchy for patent classification.

**Columns:**

| Column | Type | Description |
|--------|------|-------------|
| id | bigint | Primary key |
| name | string | Category name (e.g., "Processors") |
| parent_id | bigint | FK to self (null for parent categories) |
| default | boolean | Whether this is a default category |

**Example data:**

```
id: 1, name: "Processors", parent_id: null     <-- Parent category
id: 2, name: "CPU", parent_id: 1               <-- Subcategory of Processors
id: 3, name: "GPU", parent_id: 1               <-- Subcategory of Processors
id: 4, name: "Cache", parent_id: 1             <-- Subcategory of Processors

id: 5, name: "Memory & Storage", parent_id: null  <-- Another parent
id: 6, name: "DRAM", parent_id: 5
id: 7, name: "SRAM", parent_id: 5
```

This self-referential structure creates a tree:

```
Processors
├── CPU
├── GPU
├── Cache
├── NPU
└── ...

Memory & Storage
├── DRAM
├── SRAM
├── Flash/NAND
└── ...
```

### 2.4 The ai_patent_details Table

Stores the classification results for each patent.

**Columns:**

| Column | Type | Description |
|--------|------|-------------|
| id | bigint | Primary key |
| patent_id | bigint | FK to patents table |
| parent_category_id | bigint | FK to ai_patent_categories |
| subcategory_id | bigint | FK to ai_patent_categories |
| summary | text | 2-sentence summary from LLM |
| field_of_invention | string | 1-7 word field description |
| status | string | "unclassified", "processing", "success", "error" |
| status_message | string | Error message if failed |
| technical_principles | jsonb | Array of extracted principles |
| created_at | datetime | When created |
| updated_at | datetime | When last modified |

**Example data after successful classification:**

```
id: 1
patent_id: 123
parent_category_id: 1          # "Processors"
subcategory_id: 4              # "Cache"
summary: "A processing device with unified cache for instruction and data. The key innovation reduces snoop overhead in multi-core systems."
field_of_invention: "Cache configured to store"
status: "success"
technical_principles: [
  "Unified cache for storing instruction and data information",
  "Coherent and incoherent cacheline marking",
  "Cache hit and miss signaling based on coherency status",
  "Reduction of snoop overhead in multi-core processors"
]
```

### 2.5 The Chat, Message, and ToolCall Tables

These three tables work together to persist every LLM conversation.

**ai_patent_classifier_chats:**

| Column | Type | Description |
|--------|------|-------------|
| id | bigint | Primary key |
| user_id | bigint | Who initiated the classification |
| ai_patent_detail_id | bigint | Which patent was classified |
| ai_agent_setting_id | bigint | Which settings were used |
| model_id | string | Which LLM model was used |
| created_at | datetime | When the chat started |

**ai_patent_classifier_messages:**

| Column | Type | Description |
|--------|------|-------------|
| id | bigint | Primary key |
| chat_id | bigint | Which chat this belongs to |
| role | string | "system", "user", or "assistant" |
| content | text | The actual message content |
| model_id | string | Which model generated this (for assistant) |
| input_tokens | integer | Tokens consumed by input |
| output_tokens | integer | Tokens generated in output |
| tool_call_id | bigint | FK to tool_calls if this is a tool response |

**ai_patent_classifier_tool_calls:**

| Column | Type | Description |
|--------|------|-------------|
| id | bigint | Primary key |
| message_id | bigint | Which message triggered this |
| tool_call_id | string | Unique ID from the LLM |
| name | string | Tool name (e.g., "validate_taxonomy") |
| arguments | jsonb | Arguments passed to the tool |

**Example conversation flow:**

```
Chat #1 (for Patent US8117399B2)
│
├── Message #1
│   role: "system"
│   content: "You are a patent classification expert..."
│
├── Message #2
│   role: "user"
│   content: "<patent_content>Patent ID: US8117399B2..."
│
├── Message #3
│   role: "assistant"
│   content: null (tool call instead)
│   │
│   └── ToolCall #1
│       name: "validate_taxonomy"
│       arguments: {"category": "Processors", "subcategory": "Cache"}
│
├── Message #4
│   role: "tool"
│   content: '{"valid": true, "classification_complete": true}'
│   tool_call_id: #1
│
└── Message #5
    role: "assistant"
    content: '{"category": "Processors", "subcategory": "Cache", ...}'
    output_tokens: 487
```

---

## 3. The Agent Settings System

### 3.1 What Are Agent Settings?

An "agent setting" is a configuration record that tells the AI system:

1. What model to use (e.g., "gpt-4o")
2. What system prompt to send
3. What user prompt template to use

Think of it as the "personality and instructions" for the AI agent.

### 3.2 Single Table Inheritance (STI)

All agent settings share one database table (`ai_agent_settings`) but have different Ruby classes:

```ruby
# Base class
class AI::AgentSetting < ApplicationRecord
  self.table_name = 'ai_agent_settings'
end

# Patent classifier settings
class AI::PatentClassifier::AgentSetting < AI::AgentSetting
  # Inherits from base, stored with type = "AI::PatentClassifier::AgentSetting"
end

# Validity analysis settings
class AI::ValidityAnalysis::AgentSetting < AI::AgentSetting
  # Inherits from base, stored with type = "AI::ValidityAnalysis::AgentSetting"
end
```

When you query:

```ruby
AI::PatentClassifier::AgentSetting.find_sole_by(active: true)
```

Rails automatically adds `WHERE type = 'AI::PatentClassifier::AgentSetting'`.

### 3.3 The AgentSettingUpdateService

This service manages creating and updating agent settings safely.

**Location:** `app/services/ai/agent_setting_update_service.rb`

**What it does:**

```ruby
AI::AgentSettingUpdateService.new(
  agent_setting_class: AI::PatentClassifier::AgentSetting,
  system_prompt_template: "You are a patent expert...",
  user_prompt_template: "<patent>...</patent>",
  model_id: 'gpt-4o'
).run!
```

**Inside a transaction:**

1. Deactivate all currently active settings of this type
2. Remove default flag from all settings of this type
3. Create new setting with active: true, default: true

This ensures only one setting is ever active at a time.

### 3.4 The Setup Agent Services

Each AI agent has a setup service that loads prompts from ERB files:

**Location:** `app/services/ai/patent_classifier/setup_agent_service.rb`

```ruby
module AI
  module PatentClassifier
    class SetupAgentService
      def self.call(model_id: 'gpt-4o')
        AI::AgentSettingUpdateService.new(
          agent_setting_class: AI::PatentClassifier::AgentSetting,
          system_prompt_template: Rails.root.join(
            'lib', 'tasks', 'ai', 'patent_classifier', 'system.erb'
          ).read,
          user_prompt_template: Rails.root.join(
            'lib', 'tasks', 'ai', 'patent_classifier', 'user.erb'
          ).read,
          model_id: model_id
        ).run!
      end
    end
  end
end
```

**The ERB templates live at:**

- `lib/tasks/ai/patent_classifier/system.erb` - System prompt
- `lib/tasks/ai/patent_classifier/user.erb` - User prompt template

---

## 4. The Chat and Message Persistence System

### 4.1 Why Persist Conversations?

Every conversation with the LLM is saved to the database for:

1. **Debugging**: If classification fails, you can see exactly what was sent and received
2. **Auditing**: Track who classified what and when
3. **Cost Analysis**: Token counts enable cost tracking per user/patent
4. **Reproducibility**: Replay conversations for testing

### 4.2 The acts_as_chat Mixin

The Chat model uses a RubyLLM mixin that provides conversation management:

**Location:** `app/models/ai/patent_classifier/chat.rb`

```ruby
module AI
  module PatentClassifier
    class Chat < ApplicationRecord
      include RubyLLM::ActiveRecord::ActsAsChat

      acts_as_chat(
        message_class: 'AI::PatentClassifier::Message',
        tool_call_class: 'AI::PatentClassifier::ToolCall'
      )

      belongs_to :user
      belongs_to :ai_patent_detail
      belongs_to :ai_agent_setting, class_name: 'AI::AgentSetting'
    end
  end
end
```

The `acts_as_chat` mixin provides:

- Automatic message persistence when `ask()` is called
- Message ordering
- Tool call tracking
- Integration with RubyLLM

### 4.3 The acts_as_message Mixin

**Location:** `app/models/ai/patent_classifier/message.rb`

```ruby
module AI
  module PatentClassifier
    class Message < ApplicationRecord
      include RubyLLM::ActiveRecord::ActsAsMessage

      acts_as_message(
        chat_class: 'AI::PatentClassifier::Chat',
        tool_call_class: 'AI::PatentClassifier::ToolCall'
      )
    end
  end
end
```

Every message sent or received is automatically saved with:

- Role (system/user/assistant/tool)
- Content (the actual text or JSON)
- Token counts (input_tokens, output_tokens)
- Associated tool calls (if any)

### 4.4 The acts_as_tool_call Mixin

**Location:** `app/models/ai/patent_classifier/tool_call.rb`

```ruby
module AI
  module PatentClassifier
    class ToolCall < ApplicationRecord
      include RubyLLM::ActiveRecord::ActsAsToolCall

      acts_as_tool_call(
        message_class: 'AI::PatentClassifier::Message'
      )
    end
  end
end
```

When the LLM calls a tool (like TaxonomyValidator), the call is recorded:

- tool_call_id: Unique identifier from the LLM
- name: Tool name (e.g., "validate_taxonomy")
- arguments: JSON of the arguments passed

---

## 5. The Tool System

### 5.1 What Are LLM Tools?

Tools are functions that the LLM can call during its reasoning process. Instead of just generating text, the LLM can:

1. Decide it needs to validate something
2. Call a tool with specific arguments
3. Receive the tool's response
4. Continue generating based on that response

### 5.2 The TaxonomyValidator Tool

**Location:** `app/agents/tools/taxonomy_validator.rb`

This tool validates that the LLM's category and subcategory choices exist in the database.

```ruby
class Tools::TaxonomyValidator < RubyLLM::Tool
  description "Validates and completes the patent classification by checking taxonomy"

  param :category, type: :string, required: true,
        description: "The parent category to validate"
  param :subcategory, type: :string, required: true,
        description: "The subcategory to validate"

  def execute(category:, subcategory:)
    # 1. Find subcategories with this name
    candidate_subcategories = AI::PatentCategory
      .includes(:parent)
      .where(name: subcategory)

    return subcategory_not_found_result if candidate_subcategories.empty?

    # 2. Find the parent category
    parent_category = AI::PatentCategory
      .parent_categories
      .find_by(name: category)

    return parent_not_found_result(candidate_subcategories) if parent_category.nil?

    # 3. Check if subcategory belongs to this parent
    matching = candidate_subcategories.find { |sub| sub.parent_id == parent_category.id }

    if matching
      valid_result(category, subcategory)
    else
      invalid_combination_result(candidate_subcategories)
    end
  end

  private

  def valid_result(category, subcategory)
    {
      valid: true,
      category_exists: true,
      subcategory_exists: true,
      subcategory_exists_in_category: true,
      category: category,
      subcategory: subcategory,
      classification_complete: true  # Signals LLM to stop and output result
    }
  end

  def invalid_combination_result(candidates)
    alternatives = candidates.map { |c| c.parent.name }.uniq
    {
      valid: false,
      category_exists: true,
      subcategory_exists: true,
      subcategory_exists_in_category: false,
      alternative_categories: alternatives,
      suggestion: "Subcategory exists under: #{alternatives.join(', ')}"
    }
  end
end
```

### 5.3 How Tool Calling Works

When the LLM encounters a situation where it needs to validate:

```
LLM: "I believe this patent belongs to Processors > Cache.
      Let me validate this with the taxonomy tool."

[LLM generates a tool call]
{
  "tool_call_id": "call_abc123",
  "name": "validate_taxonomy",
  "arguments": {"category": "Processors", "subcategory": "Cache"}
}

[System executes the tool]
TaxonomyValidator.execute(category: "Processors", subcategory: "Cache")

[Tool returns result]
{
  "valid": true,
  "classification_complete": true
}

[Result sent back to LLM]

LLM: "The validation succeeded. Here is my final classification:
      {category: 'Processors', subcategory: 'Cache', ...}"
```

### 5.4 Registering Tools with the Chat

Tools are registered when creating the chat:

```ruby
chat = AI::PatentClassifier::Chat.create!(...)
      .with_schema(Schema)
      .with_tool(Tools::TaxonomyValidator.new)
```

The `with_tool` method tells RubyLLM to:

1. Include the tool definition in the system message
2. Handle tool calls when the LLM makes them
3. Execute the tool and return results
4. Save tool calls to the database

---

## 6. Patent Classification Flow

### 6.1 Complete Flow Diagram

```
                                    +------------------+
                                    |      User        |
                                    +--------+---------+
                                             |
                                             | Clicks "Classify"
                                             v
                                    +------------------+
                                    |   Controller     |
                                    +--------+---------+
                                             |
                                             | Calls service
                                             v
+------------------+               +------------------+
| AgentSetting     |<--------------+     Service      |
| (from database)  |               +--------+---------+
+------------------+                        |
       |                                    |
       | system_prompt                      |
       | user_prompt_template               |
       | model_id                           |
       |                                    v
       |                           +------------------+
       +-------------------------->|      Chat        |
                                   | (created in DB)  |
                                   +--------+---------+
                                            |
                                            | .with_schema(Schema)
                                            | .with_tool(TaxonomyValidator)
                                            | .with_temperature(0.1)
                                            | .with_instructions(system_prompt)
                                            |
                                            v
                                   +------------------+
                                   |     RubyLLM      |
                                   +--------+---------+
                                            |
                                            | HTTP request to OpenAI
                                            v
                                   +------------------+
                                   |    GPT-4o API     |
                                   +--------+---------+
                                            |
                                            | Response with tool call
                                            v
                                   +------------------+
                                   | TaxonomyValidator|
                                   +--------+---------+
                                            |
                                            | Validation result
                                            v
                                   +------------------+
                                   |    GPT-4o API     |
                                   | (continues)      |
                                   +--------+---------+
                                            |
                                            | Final JSON response
                                            v
                                   +------------------+
                                   |     Service      |
                                   | (parses result)  |
                                   +--------+---------+
                                            |
                                            | Updates database
                                            v
                                   +------------------+
                                   | ai_patent_detail |
                                   | (status=success) |
                                   +------------------+
                                            |
                                            | after_save callback
                                            v
                                   +------------------+
                                   |TechnicalPrinciple|
                                   | (with embeddings)|
                                   +------------------+
```

### 6.2 The Service Code

**Location:** `app/services/ai/patent_classifier/service.rb`

```ruby
module AI
  module PatentClassifier
    class Service
      def initialize(user:, patent:, patent_detail:, parent_categories:)
        @user = user
        @patent = patent
        @patent_detail = patent_detail
        @parent_categories = parent_categories
      end

      def call
        # 1. Get response from LLM (via chat)
        response = agent_response

        # 2. Find the category record
        parent_category = AI::PatentCategory.find_by(name: response[:category])
        return update_with_error! if parent_category.blank?

        # 3. Find the subcategory record
        subcategory = parent_category.subcategories.find_by(name: response[:subcategory])
        return update_with_error! if subcategory.blank?

        # 4. Save the results
        update_ai_patent_detail(
          parent_category,
          subcategory,
          response[:summary],
          response[:field_of_invention],
          response[:technical_principles]
        )
      end

      private

      def agent_response
        @agent_response ||= chat
          .with_temperature(0.1)
          .with_instructions(agent_setting.system_prompt)
          .ask(agent_setting.user_prompt(user_prompt_context))
          .content
          .with_indifferent_access
      end

      def chat
        @chat ||= AI::PatentClassifier::Chat.create!(
          user: @user,
          ai_patent_detail: @patent.ai_patent_detail,
          ai_agent_setting: agent_setting,
          model_id: agent_setting.model_id
        ).with_schema(Schema).with_tool(Tools::TaxonomyValidator.new)
      end

      def agent_setting
        @agent_setting ||= AI::PatentClassifier::AgentSetting.find_sole_by(active: true)
      end

      def user_prompt_context
        {
          patent_id: @patent_detail.external_id,
          title: @patent_detail.title,
          independent_claims: @patent_detail.independent_claims.first(5).pluck(:text).join("\n"),
          description: @patent_detail.description,
          taxonomy: @parent_categories.map do |cat|
            {
              parent_category: cat.name,
              subcategories: cat.subcategories.map(&:name).sort.join(', ')
            }
          end
        }
      end
    end
  end
end
```

### 6.3 The Schema Definition

**Location:** `app/services/ai/patent_classifier/schema.rb`

The schema enforces the structure of the LLM response:

```ruby
module AI
  module PatentClassifier
    class Schema < RubyLLM::Schema
      array :technical_principles,
            description: 'The technical principles from the patent',
            of: :string

      string :primary_domain,
             description: 'Brief description of main technology domain'

      string :category,
             description: 'The category choice'

      string :category_reasoning,
             description: 'Why this category'

      string :subcategory,
             description: 'The subcategory choice'

      string :subcategory_reasoning,
             description: 'Why this subcategory'

      string :field_of_invention,
             description: '1-7 words based on first independent claim'

      string :summary,
             description: '2 sentences about device and innovation'

      object :confidence_scores do
        number :overall_classification_confidence, minimum: 0, maximum: 1
        number :category_confidence, minimum: 0, maximum: 1
        number :subcategory_confidence, minimum: 0, maximum: 1
      end
    end
  end
end
```

This schema is sent to the LLM as part of the request, telling it exactly what JSON structure to return.

---

## 7. RubyLLM Integration

### 7.1 What is RubyLLM?

RubyLLM is a Ruby gem that provides a unified interface to various LLM providers (OpenAI, Anthropic, etc.). Atlantic IP uses it for all AI operations.

### 7.2 Key Methods

**Creating a chat:**

```ruby
chat = RubyLLM.chat(model: 'gpt-4o')
```

**Setting temperature:**

```ruby
chat.with_temperature(0.1)  # Low = more deterministic
```

**Setting system prompt:**

```ruby
chat.with_instructions("You are a patent expert...")
```

**Enforcing response schema:**

```ruby
chat.with_schema(MySchema)  # Response must match this structure
```

**Registering tools:**

```ruby
chat.with_tool(MyTool.new)
chat.with_tools(Tool1.new, Tool2.new)  # Multiple tools
```

**Sending a message:**

```ruby
response = chat.ask("Classify this patent: ...")
response.content  # The parsed JSON response
```

### 7.3 Embedding Generation

For semantic search, RubyLLM generates embeddings:

```ruby
result = RubyLLM.embed("Some text to embed")
result.vectors  # Returns 1536-dimensional array
```

---

## 8. Technical Principles and Embeddings

### 8.1 What Are Technical Principles?

During classification, the LLM extracts 3-6 "technical principles" from each patent. These are the core innovations described in the patent.

**Example for a cache coherency patent:**

```json
[
  "Unified cache for storing instruction and data information",
  "Coherent and incoherent cacheline marking",
  "Cache hit and miss signaling based on coherency status",
  "Reduction of snoop overhead in multi-core processors"
]
```

### 8.2 The TechnicalPrinciple Model

**Location:** `app/models/technical_principle.rb`

```ruby
class TechnicalPrinciple < ApplicationRecord
  belongs_to :ai_patent_detail, class_name: 'AI::PatentDetail'

  # Enable vector similarity search
  has_neighbors :embedding

  # Auto-generate embedding before saving
  before_validation :generate_embedding, on: :create

  private

  def generate_embedding
    return if principle_text.blank?
    result = RubyLLM.embed(principle_text)
    self.embedding = result.vectors
  end
end
```

### 8.3 The Embedding Vector

Each technical principle is converted to a 1536-dimensional vector using OpenAI's text-embedding-3-small model. This vector captures the semantic meaning of the text.

**Database column:**

```sql
embedding VECTOR(1536)  -- pgvector type
```

**Index for fast search:**

```sql
CREATE INDEX ON technical_principles
  USING hnsw (embedding vector_cosine_ops);
```

The HNSW (Hierarchical Navigable Small World) index enables fast approximate nearest neighbor search.

### 8.4 Automatic Creation After Classification

When a patent is successfully classified, the after_save callback creates TechnicalPrinciple records:

**In AI::PatentDetail:**

```ruby
after_save :create_technical_principle_records, if: :should_create_principles?

def should_create_principles?
  saved_change_to_status? && status == 'success' && technical_principles.present?
end

def create_technical_principle_records
  technical_principle_records.destroy_all

  technical_principles.each do |principle_text|
    TechnicalPrinciple.create!(
      ai_patent_detail: self,
      principle_text: principle_text
      # embedding is auto-generated by before_validation
    )
  end
end
```

---

## 9. The Validity Analysis System

### 9.1 Purpose

Validity Analysis evaluates patent eligibility under the Alice framework (Supreme Court case Alice Corp. v. CLS Bank).

The analysis follows two steps:

1. **Step 1 (Subject Matter)**: Is the claim directed to an abstract idea or natural phenomenon?
2. **Step 2 (Inventive Concept)**: If yes, does it contain an inventive concept that transforms it?

### 9.2 Database Tables

- `ai_validity_analysis_details`: Stores analysis results
- `ai_validity_analysis_chats`: Conversation records
- `ai_validity_analysis_messages`: Individual messages
- `ai_validity_analysis_tool_calls`: Tool invocations

### 9.3 Result Fields

| Field | Type | Values |
|-------|------|--------|
| subject_matter | enum | abstract, natural_phenomenon, patentable |
| inventive_concept | enum | skipped, inventive, uninventive |
| overall_eligibility | enum | eligible, ineligible |
| validity_score | integer | 1-5 |

---

## 10. The Infringement Analysis System

### 10.1 Purpose

Infringement Analysis compares patent claims against products to detect potential infringement. This is the most complex AI system in Atlantic IP.

### 10.2 Multi-Agent Architecture

Unlike classification (single agent), infringement uses multiple specialized agents:

1. **ClaimElementExtraction**: Decomposes claims into elements
2. **ProductDiscovery**: Finds potentially infringing products
3. **ClaimEvidenceFinder**: Searches for evidence
4. **ClaimEvidenceMatcher**: Matches evidence to claim elements
5. **ProductAnalyser**: Analyzes products against claims
6. **EvidenceAnalyzerScoring**: Scores infringement likelihood

### 10.3 Execution State Machine

The analysis runs through steps:

```
Execution (pending)
     |
     v
Step 1: SetupData
├── Extract claim elements
└── Discover products
     |
     v
Step 2: GenerateReports
     |
     v
Step 3: ProcessReports
     |
     v
Step 4: ProcessElementReports
     |
     v
Step 5: CompleteExecution
     |
     v
Execution (success)
```

Each step can have multiple chats (one per agent invocation).

### 10.4 Database Tables

- `ai_infringement_executions`: Main workflow record
- `ai_infringement_execution_steps`: State machine steps
- `ai_infringement_execution_claims`: Patent claims
- `ai_infringement_execution_claim_elements`: Decomposed elements
- `ai_infringement_execution_products`: Products being analyzed
- `ai_infringement_chats`: Agent conversations (STI)
- `ai_infringement_messages`: Messages
- `ai_infringement_tool_calls`: Tool calls
- `ai_infringement_reports`: Final reports
- `ai_infringement_report_claim_elements`: Element-level analysis
- `ai_infringement_report_evidences`: Evidence items

---

## 11. Key Design Patterns

### 11.1 Single Table Inheritance (STI)

Used for AgentSetting and Chat to share table structure while having specialized behavior:

```ruby
# All stored in ai_agent_settings table
AI::PatentClassifier::AgentSetting < AI::AgentSetting
AI::ValidityAnalysis::AgentSetting < AI::AgentSetting
AI::Infringement::ClaimElementExtraction::AgentSetting < AI::AgentSetting
```

### 11.2 Service Objects

Business logic is extracted from models into service classes:

```ruby
# Instead of putting logic in Patent model:
AI::PatentClassifier::Service.new(patent: patent).call
```

### 11.3 ERB Templates for Prompts

Prompts are stored as ERB templates, allowing dynamic content:

```erb
<!-- user.erb -->
<patent_content>
Patent ID: <%= context[:patent_id] %>
Title: <%= context[:title] %>
Claims: <%= context[:independent_claims] %>
</patent_content>
```

### 11.4 Callbacks for Side Effects

After-save callbacks handle secondary operations:

```ruby
# In AI::PatentDetail
after_save :create_technical_principle_records, if: :should_create_principles?
```

### 11.5 Transaction-Safe Updates

Settings updates use transactions to maintain consistency:

```ruby
# Only one setting active at a time
ActiveRecord::Base.transaction do
  deactivate_all_current
  create_new_active_setting
end
```

---

## 12. File Reference

### Models

| File | Description |
|------|-------------|
| `app/models/ai/agent_setting.rb` | Base agent configuration |
| `app/models/ai/patent_detail.rb` | Classification results |
| `app/models/ai/patent_category.rb` | Taxonomy hierarchy |
| `app/models/ai/patent_classifier/agent_setting.rb` | Classifier settings |
| `app/models/ai/patent_classifier/chat.rb` | Classifier chat |
| `app/models/ai/patent_classifier/message.rb` | Classifier messages |
| `app/models/ai/patent_classifier/tool_call.rb` | Classifier tool calls |
| `app/models/technical_principle.rb` | Embeddings for search |

### Services

| File | Description |
|------|-------------|
| `app/services/ai/agent_setting_update_service.rb` | Settings management |
| `app/services/ai/patent_classifier/service.rb` | Classification orchestrator |
| `app/services/ai/patent_classifier/schema.rb` | Response schema |
| `app/services/ai/patent_classifier/setup_agent_service.rb` | Setup prompts |

### Tools

| File | Description |
|------|-------------|
| `app/agents/tools/taxonomy_validator.rb` | Category validation tool |

### Prompts

| File | Description |
|------|-------------|
| `lib/tasks/ai/patent_classifier/system.erb` | System prompt |
| `lib/tasks/ai/patent_classifier/user.erb` | User prompt template |

### Migrations

| File | Description |
|------|-------------|
| `db/migrate/*_create_ai_agent_settings.rb` | Agent settings table |
| `db/migrate/*_create_ai_patent_details.rb` | Patent details table |
| `db/migrate/*_create_ai_patent_classifier_chats.rb` | Chats table |
| `db/migrate/*_create_ai_patent_classifier_messages.rb` | Messages table |
| `db/migrate/*_create_ai_patent_classifier_tool_calls.rb` | Tool calls table |

---

## Summary

The Atlantic IP AI system follows a consistent pattern across all its features:

1. **Agent Settings** store configurable prompts and model selection in the database
2. **Services** orchestrate the AI calls using those settings
3. **Chats** create persistent conversation records
4. **Messages** capture every request and response
5. **Tool Calls** record when the LLM uses validation tools
6. **Results** are stored in domain-specific tables with appropriate relationships

This architecture provides flexibility (change prompts without code), auditability (every AI interaction is logged), and reliability (validation tools prevent invalid outputs).
