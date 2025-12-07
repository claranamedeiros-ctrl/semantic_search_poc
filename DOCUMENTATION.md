# Semantic Search POC - Technical Documentation

## Overview

This is a **STANDALONE** Proof of Concept (POC) for patent semantic search. It does NOT require the parent atlantic-ips repo.

The pipeline:
1. Imports patent JSON files into PostgreSQL
2. Uses GPT-4o with TaxonomyValidator tool to classify patents and extract technical principles
3. Generates vector embeddings for each technical principle
4. Enables semantic search using pgvector with HNSW indexing
5. Uses softmin scoring to rank results by relevance

---

## Prerequisites

1. **PostgreSQL 14+** with pgvector extension
2. **Ruby 3.4.x**
3. **OpenAI API Key** (stored in `.env.poc` file)

### Installing on macOS

```bash
# PostgreSQL
brew install postgresql@16
brew services start postgresql@16

# pgvector
brew install pgvector

# Ruby (via rbenv)
rbenv install 3.4.5
rbenv local 3.4.5
```

---

## Quick Start

```bash
# 1. Navigate to this folder
cd semantic_search_poc

# 2. Verify .env.poc exists with API key
cat .env.poc

# 3. Set database credentials
export POSTGRES_USER="your_username"
export POSTGRES_PASSWORD=""
export SECRET_KEY_BASE="any_string"

# 4. Install gems
bundle install

# 5. Create database
createdb semantic_search_poc
psql semantic_search_poc -c "CREATE EXTENSION IF NOT EXISTS vector;"

# 6. Run migrations
RAILS_ENV=poc bin/rails db:migrate

# 7. Setup categories and user
RAILS_ENV=poc bin/rails runner db/setup_database.rb

# 8. Import and test one patent
RAILS_ENV=poc bin/rails runner db/import_one_patent.rb
RAILS_ENV=poc bin/rails runner db/end_to_end_test.rb
```

---

## File Structure

```
semantic_search_poc/
├── .env.poc                         # OpenAI API key (loaded automatically)
├── app/
│   ├── agents/
│   │   └── tools/
│   │       └── taxonomy_validator.rb  # LLM validation tool
│   ├── models/
│   │   ├── technical_principle.rb   # Embeddings + search logic
│   │   ├── ai/
│   │   │   ├── patent_category.rb   # Categories/subcategories
│   │   │   └── patent_detail.rb     # Classification results
│   │   ├── patent.rb                # Patent record
│   │   ├── patent_detail.rb         # Patent metadata
│   │   ├── independent_claim.rb     # Patent claims
│   │   └── user.rb                  # User model
│   └── services/
│       └── ai/patent_classifier/
│           ├── service.rb           # Main classifier
│           └── schema.rb            # GPT response schema
├── config/
│   ├── application.rb               # Rails app
│   ├── boot.rb                      # Loads .env.poc
│   ├── database.yml                 # DB config
│   ├── environments/poc.rb          # POC settings
│   └── initializers/
│       ├── inflections.rb           # AI acronym
│       └── ruby_llm.rb              # OpenAI config
├── db/
│   ├── migrate/                     # Database migrations
│   ├── setup_database.rb            # Create categories + user
│   ├── import_one_patent.rb         # Import single patent
│   ├── end_to_end_test.rb           # Full pipeline test
│   └── semantic_search.rb           # Search script
├── patents/                         # Patent JSON files
├── spec/fixtures/ai/patent_classifier/
│   ├── system.erb                   # GPT system prompt
│   └── user.erb                     # GPT user prompt
├── Gemfile                          # Dependencies
└── ground_truth.csv                 # Test queries
```

---

## Key Components

### 1. TechnicalPrinciple Model

The core model for semantic search:

- **`principle_text`**: The extracted technical principle
- **`embedding`**: 1536-dim vector (OpenAI text-embedding-3-small)
- **`has_neighbors :embedding`**: Neighbor gem for pgvector

**Key methods:**
```ruby
# Simple similarity search
TechnicalPrinciple.search_by_similarity("cache coherency", limit: 10)

# Softmin-weighted search (recommended)
TechnicalPrinciple.search_with_softmin("cache coherency", beta: 5.0, limit: 20)
```

**Auto embedding:** `before_validation :generate_embedding, on: :create` calls RubyLLM automatically.

### 2. AI::PatentDetail Model

Stores classification results:

- **`parent_category`**: e.g., "Processors"
- **`subcategory`**: e.g., "Cache"
- **`technical_principles`**: JSONB array of principles
- **`status`**: unclassified, processing, success, error

**After save:** When status = 'success', auto-creates TechnicalPrinciple records with embeddings.

### 3. Patent Classifier Service

Orchestrates classification:

1. Calls GPT-4o with patent content
2. Uses TaxonomyValidator tool for self-correction
3. Uses Schema class for structured JSON output
4. Saves results to AI::PatentDetail

```ruby
AI::PatentClassifier::Service.new(
  user: User.first,
  patent: patent,
  patent_detail: patent.patent_details.first,
  parent_categories: AI::PatentCategory.parent_categories.includes(:subcategories)
).call
```

### 4. TaxonomyValidator Tool

Located at `app/agents/tools/taxonomy_validator.rb`.

This tool validates category-subcategory combinations against the database. When the LLM proposes a classification:

1. Tool checks if the subcategory exists
2. Tool checks if the parent category exists
3. Tool checks if the subcategory belongs to the proposed parent category
4. If valid: returns `classification_complete: true`
5. If invalid: returns suggestions and the LLM retries

This ensures all classifications use valid taxonomy entries.

**Tool parameters:**
```ruby
param :category, type: :string, required: true
param :subcategory, type: :string, required: true
```

**Return values:**
- `valid`: boolean indicating if combination is valid
- `category_exists`: boolean
- `subcategory_exists`: boolean
- `subcategory_exists_in_category`: boolean
- `classification_complete`: true when validation passes
- `alternative_categories`: array of valid parents if mismatch
- `suggestion`: human-readable suggestion for correction

### 5. Classification Schema

GPT must return structured output matching this schema:
```ruby
array :technical_principles  # 3-6 principles
string :category             # Category name
string :subcategory          # Subcategory name
string :field_of_invention   # 1-7 words
string :summary              # 2 sentences
object :confidence_scores    # Confidence metrics
```

### 6. Prompt Templates

- **`spec/fixtures/ai/patent_classifier/system.erb`**: Classifier role and workflow
- **`spec/fixtures/ai/patent_classifier/user.erb`**: Patent content template

---

## Database Schema

### technical_principles

```sql
CREATE TABLE technical_principles (
  id BIGINT PRIMARY KEY,
  ai_patent_detail_id BIGINT NOT NULL,
  principle_text VARCHAR NOT NULL,
  embedding VECTOR(1536),
  created_at TIMESTAMP,
  updated_at TIMESTAMP
);

CREATE INDEX ON technical_principles
  USING hnsw (embedding vector_cosine_ops);
```

### ai_patent_details

```sql
CREATE TABLE ai_patent_details (
  id BIGINT PRIMARY KEY,
  patent_id BIGINT NOT NULL,
  parent_category_id BIGINT,
  subcategory_id BIGINT,
  field_of_invention VARCHAR,
  status VARCHAR DEFAULT 'processing',
  summary VARCHAR,
  technical_principles JSONB DEFAULT '[]',
  created_at TIMESTAMP,
  updated_at TIMESTAMP
);
```

### ai_patent_categories

```sql
CREATE TABLE ai_patent_categories (
  id BIGINT PRIMARY KEY,
  name VARCHAR NOT NULL,
  parent_id BIGINT,           -- NULL for parent categories
  created_at TIMESTAMP,
  updated_at TIMESTAMP
);
```

---

## Softmin Scoring Algorithm

Standard averaging treats all principles equally. Softmin gives exponentially more weight to best matches.

**Formula:**
```
softmin = SUM(exp(-beta * dist) * dist) / SUM(exp(-beta * dist))
```

**Parameters:**
- **beta = 0**: Simple average
- **beta = 5**: Strong preference for best matches (recommended)
- **beta = 10+**: Almost pure minimum

**Example:**

Patent A: distances = [0.1, 0.9, 0.9, 0.9]
- Average: 0.70
- Softmin (beta=5): 0.19 (ranks higher due to one excellent match)

Patent B: distances = [0.5, 0.5, 0.5, 0.5]
- Average: 0.50
- Softmin (beta=5): 0.50

---

## Running the Pipeline

### Full Pipeline

```bash
# Import + classify + embed + search
RAILS_ENV=poc bin/rails runner db/end_to_end_test.rb
```

### Individual Steps

```bash
# Setup database
RAILS_ENV=poc bin/rails runner db/setup_database.rb

# Import patent
RAILS_ENV=poc bin/rails runner db/import_one_patent.rb

# Search
RAILS_ENV=poc bin/rails runner db/semantic_search.rb "cache coherency" 10
```

### Reset Data (to run again)

```bash
psql semantic_search_poc -c "UPDATE ai_patent_details SET status = 'unclassified', status_message = NULL, technical_principles = '[]', parent_category_id = NULL, subcategory_id = NULL, field_of_invention = NULL, summary = NULL; DELETE FROM technical_principles;"
```

### Clean Database Completely

```bash
psql semantic_search_poc -c "DELETE FROM technical_principles; DELETE FROM ai_patent_details; DELETE FROM independent_claims; DELETE FROM patent_details; DELETE FROM patents;"
```

---

## Environment Configuration

The POC loads environment variables from `.env.poc` automatically via `config/boot.rb`:

```ruby
require 'dotenv'
Dotenv.load(File.expand_path('../.env.poc', __dir__))
```

Required variables:
- `OPENAI_API_KEY`: Your OpenAI API key (stored in .env.poc)
- `POSTGRES_USER`: Database username
- `POSTGRES_PASSWORD`: Database password (can be empty)
- `SECRET_KEY_BASE`: Any random string

---

## Troubleshooting

### "OPENAI_API_KEY not set" or "UnauthorizedError"
Check that `.env.poc` exists and contains a valid API key:
```bash
cat .env.poc
```

### "pgvector extension not found"
```bash
brew install pgvector
psql semantic_search_poc -c "CREATE EXTENSION vector;"
```

### "No embeddings found"
Run classification first:
```bash
RAILS_ENV=poc bin/rails runner db/end_to_end_test.rb
```

### Classification fails with "incorrect category"
Check `ai_patent_categories` table has the category:
```bash
RAILS_ENV=poc bin/rails runner "puts AI::PatentCategory.pluck(:name)"
```

### Classification takes too long
GPT-4o with TaxonomyValidator typically takes 5-10 seconds. If it takes longer, check your network connection.

### Benchmark gem warning
If you see a warning about `benchmark.rb` no longer being part of default gems in Ruby 3.5.0, add `gem "benchmark"` to your Gemfile.

---

## Cost Estimates

Per patent:
- **GPT-4o Classification**: ~$0.01-0.05 (depends on patent length and retries)
- **Embeddings**: ~$0.000003 (negligible)

---

## Adding New Patents

1. Add JSON to `patents/` folder
2. Import: `RAILS_ENV=poc bin/rails runner db/import_patents.rb`

**JSON format:**
```json
{
  "patent_id": "US1234567B2",
  "title": "Patent Title",
  "abstract": "Abstract...",
  "description": "Full description...",
  "claims": [
    {"number": "1", "text": "Claim...", "independent": true}
  ]
}
```
