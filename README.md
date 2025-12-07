# Semantic Search POC

A **STANDALONE** Proof of Concept for patent semantic search using pgvector and OpenAI embeddings.

This POC is completely independent - it does NOT require the atlantic-ips parent repo.

---

## Quick Start

```bash
# 1. Navigate to THIS folder
cd semantic_search_poc

# 2. Verify .env.poc file exists with your OpenAI API key
cat .env.poc
# Should contain: OPENAI_API_KEY="sk-proj-your-key-here"

# 3. Set database credentials
export POSTGRES_USER="your_username"
export POSTGRES_PASSWORD=""
export SECRET_KEY_BASE="any_random_string"

# 4. Install dependencies
bundle install

# 5. Create database with pgvector
createdb semantic_search_poc
psql semantic_search_poc -c "CREATE EXTENSION IF NOT EXISTS vector;"

# 6. Run migrations
RAILS_ENV=poc bin/rails db:migrate

# 7. Setup categories and test user
RAILS_ENV=poc bin/rails runner db/setup_database.rb

# 8. Import ONE patent
RAILS_ENV=poc bin/rails runner db/import_one_patent.rb

# 9. Run complete end-to-end test (classify + embed + search)
RAILS_ENV=poc bin/rails runner db/end_to_end_test.rb
```

Expected timing:
- Classification: ~5-10 seconds (GPT-4o with TaxonomyValidator tool)
- Embedding generation: ~2-3 seconds (OpenAI text-embedding-3-small)
- Search: ~500-700ms

---

## Requirements

- Ruby 3.4.x
- PostgreSQL 14+ with pgvector extension
- OpenAI API key (in `.env.poc` file)

---

## File Structure

```
semantic_search_poc/
├── .env.poc                         # OpenAI API key (required)
├── app/
│   ├── agents/
│   │   └── tools/
│   │       └── taxonomy_validator.rb  # LLM self-correction tool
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
│           ├── service.rb           # Main classifier (uses GPT-5)
│           └── schema.rb            # Structured output schema
├── config/
│   ├── application.rb               # Rails app config
│   ├── boot.rb                      # Loads .env.poc automatically
│   ├── database.yml                 # Database config
│   ├── environments/poc.rb          # POC environment settings
│   └── initializers/
│       ├── inflections.rb           # AI acronym handling
│       └── ruby_llm.rb              # OpenAI API configuration
├── db/
│   ├── migrate/                     # Database migrations
│   ├── setup_database.rb            # Creates categories + test user
│   ├── import_one_patent.rb         # Imports US8117399B2
│   ├── end_to_end_test.rb           # Full pipeline test
│   └── semantic_search.rb           # Standalone search script
├── patents/                         # Patent JSON files
├── spec/fixtures/ai/patent_classifier/
│   ├── system.erb                   # GPT system prompt
│   └── user.erb                     # GPT user prompt template
├── Gemfile                          # Ruby dependencies
└── ground_truth.csv                 # Test queries with expected results
```

---

## Key Documentation Files

| File | Description |
|------|-------------|
| `CLAUDE_INSTRUCTIONS.md` | Step-by-step guide for Claude Code to run the pipeline |
| `DOCUMENTATION.md` | Full technical documentation |
| `CLAUDE_CONTEXT.md` | Context and troubleshooting for Claude |
| `SOFTMIN_IMPLEMENTATION.md` | Softmin scoring algorithm details |
| `atlantic_AI_system_design.md` | Complete AI architecture documentation |

---

## Quick Commands

```bash
# Full end-to-end test
RAILS_ENV=poc bin/rails runner db/end_to_end_test.rb

# Import a patent
RAILS_ENV=poc bin/rails runner db/import_one_patent.rb

# Search
RAILS_ENV=poc bin/rails runner db/semantic_search.rb "your query" 10

# Reset data (to run test again)
psql semantic_search_poc -c "UPDATE ai_patent_details SET status = 'unclassified', status_message = NULL, technical_principles = '[]', parent_category_id = NULL, subcategory_id = NULL, field_of_invention = NULL, summary = NULL; DELETE FROM technical_principles;"
```

---

## How It Works

1. **Import**: Load patent JSON (title, abstract, description, claims)
2. **Classify**: GPT-4o with TaxonomyValidator extracts 3-6 "technical principles" per patent
3. **Embed**: OpenAI generates 1536-dim vectors for each principle
4. **Store**: pgvector with HNSW index for fast similarity search
5. **Search**: Softmin-weighted scoring ranks patents by semantic relevance

---

## The TaxonomyValidator Tool

The classification service uses a self-correction tool called TaxonomyValidator. When GPT-4o proposes a category and subcategory, the tool validates them against the database:

- If valid: returns `classification_complete: true` and GPT outputs the final result
- If invalid: returns suggestions for correct categories and GPT tries again

This ensures classifications always use valid taxonomy entries from the database.
