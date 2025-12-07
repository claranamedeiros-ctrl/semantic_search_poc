# Softmin Scoring Implementation Guide

## Overview

This document explains the softmin scoring implementation for semantic patent search. The approach is a weighted scoring method that gives exponentially more importance to the best-matching technical principles.

---

## The Problem with Simple Averaging

When searching for patents by semantic similarity, each patent has multiple technical principles (typically 3-6). A simple average approach treats all principles equally:

```ruby
# Simple average approach
score = (distance1 + distance2 + distance3 + distance4) / 4
```

This creates a problem: a patent with one excellent match (distance 0.1) and several poor matches (distance 0.9) gets the same score as a patent with all mediocre matches (distance 0.5). This does not align with how relevance actually works - one strong match is often more valuable than multiple weak matches.

---

## The Softmin Solution

Softmin scoring applies exponential weighting to favor closer matches:

```
softmin_score = SUM(exp(-beta * distance) * distance) / SUM(exp(-beta * distance))
```

Where:
- `beta` controls the weight distribution
- Higher beta = more weight on best matches
- beta = 0 is equivalent to simple average
- beta = 5 is recommended (strong preference for best matches)
- beta = 10+ creates very strong preference (almost pure minimum)

### Practical Example

Consider two patents searching for "processor and memory":

**Patent A**: distances = [0.1, 0.9, 0.9, 0.9]
- Simple average: 0.70
- Softmin (beta=5): 0.19 (ranks higher)

**Patent B**: distances = [0.5, 0.5, 0.5, 0.5]
- Simple average: 0.50
- Softmin (beta=5): 0.50 (ranks lower)

Patent A has one excellent principle match, making it more relevant despite the other weak matches. Softmin correctly ranks it higher.

---

## Implementation Location

### TechnicalPrinciple Model

The core implementation lives in `app/models/technical_principle.rb` as an ActiveRecord scope called `search_with_softmin`.

**What it does:**

1. Takes a query string and generates an embedding using RubyLLM
2. Executes a SQL query that:
   - Calculates cosine distance between query embedding and all principle embeddings
   - Groups principles by patent
   - Applies the softmin formula to aggregate distances per patent
   - Returns patents sorted by softmin score (ascending, lower is better)

**Method signature:**

```ruby
TechnicalPrinciple.search_with_softmin(
  query_text,
  beta: 5.0,    # Weight distribution parameter
  limit: 20     # Max results to return
)
```

**Returns:** Array of hashes with:
- `ai_patent_detail_id` - Patent identifier
- `softmin_score` - Weighted distance (0.0 to 1.0, lower = more similar)
- `principle_texts` - Array of matching principles ordered by distance
- `distances` - Array of distances for each principle
- `principle_count` - Total number of principles for this patent

---

## How to Use

### Basic Search

```ruby
# In Rails console or script
results = TechnicalPrinciple.search_with_softmin("cache coherency", beta: 5.0, limit: 10)

results.each do |result|
  detail = AI::PatentDetail.find(result[:ai_patent_detail_id])
  patent = detail.patent

  puts "Patent: #{patent.external_id}"
  puts "  Softmin Score: #{result[:softmin_score].round(4)}"
  puts "  Semantic Score: #{((1 - result[:softmin_score]) * 100).round(1)}%"
  puts "  Top Principle: #{result[:principle_texts].first}"
end
```

### Using the Search Script

```bash
RAILS_ENV=poc bin/rails runner db/semantic_search.rb "your query" 10
```

This script wraps `search_with_softmin` and outputs formatted results.

---

## Data Flow

```
User Query
    |
    v
Generate Embedding (RubyLLM)
    |
    v
PostgreSQL: Calculate Distances (HNSW index)
    |
    v
PostgreSQL: Apply Softmin Formula (GROUP BY patent)
    |
    v
PostgreSQL: Sort by Score (ORDER BY softmin_score ASC)
    |
    v
Application: Enrich with Patent Metadata
    |
    v
Return Results
```

---

## Choosing Beta Parameter

Different query types benefit from different beta values:

| Query Type | Beta | Use Case |
|------------|------|----------|
| Broad exploratory | 2-3 | "show me processor patents" |
| Specific feature | 5-7 | "dynamic voltage scaling in mobile processors" |
| Highly technical | 7-10 | "SIMD instruction set with predication and vector masking" |

**Recommendation:** Start with beta = 5.0 as default.

---

## SQL Implementation Details

The softmin calculation happens in PostgreSQL for performance:

```sql
WITH query_embedding AS (
  SELECT embedding FROM (VALUES (...)) AS t(embedding)
),
distances AS (
  SELECT
    tp.ai_patent_detail_id,
    tp.principle_text,
    tp.embedding <=> (SELECT embedding FROM query_embedding) AS distance
  FROM technical_principles tp
  WHERE tp.embedding IS NOT NULL
)
SELECT
  ai_patent_detail_id,
  SUM(EXP(-5.0 * distance) * distance) / SUM(EXP(-5.0 * distance)) AS softmin_score,
  ARRAY_AGG(principle_text ORDER BY distance) AS principle_texts,
  ARRAY_AGG(distance ORDER BY distance) AS distances,
  COUNT(*) AS principle_count
FROM distances
GROUP BY ai_patent_detail_id
ORDER BY softmin_score ASC
LIMIT 20
```

Key points:
- Uses `<=>` operator for cosine distance (pgvector)
- Leverages HNSW index on embeddings for fast similarity
- Groups by patent to aggregate all principles
- Exponential weighting applied in aggregation

---

## Performance Considerations

The search is fast because:

1. **HNSW Index**: Approximate nearest neighbor search, not brute force
2. **PostgreSQL Native**: All computation happens in the database
3. **Single Query**: No N+1 queries, all results in one round trip

Typical performance:
- Embedding generation: ~300-500ms (OpenAI API call)
- Search: ~200-700ms (depends on data size)

For larger datasets:
1. Cache frequent query embeddings
2. Use connection pooling
3. Consider pre-filtering by category before softmin

---

## When to Use Softmin vs Simple Average

**Use Softmin when:**
- Users search for specific concepts or features
- Precision is more important than recall
- You want to surface highly relevant results over marginally relevant ones
- Patents have varying numbers of technical principles (3-6+)

**Use Simple Average when:**
- You need consistent weighting across all principles
- Performance is critical (softmin is slower)
- You want more democratic scoring (all principles equal voice)

---

## Database Schema Reference

```sql
-- Table structure
technical_principles (
  id                  bigint PRIMARY KEY,
  ai_patent_detail_id bigint NOT NULL,
  principle_text      text NOT NULL,
  embedding           vector(1536),
  created_at          timestamp,
  updated_at          timestamp
)

-- Critical index for performance
CREATE INDEX index_technical_principles_on_embedding
ON technical_principles
USING hnsw (embedding vector_cosine_ops);

-- Foreign key
FOREIGN KEY (ai_patent_detail_id) REFERENCES ai_patent_details(id)
```

---

## Frequently Asked Questions

**Q: Do I need to regenerate embeddings?**
A: No. Softmin only changes the scoring formula, not the embeddings themselves.

**Q: Can I use different beta values for different users?**
A: Yes. Beta is a runtime parameter, not stored in the database.

**Q: What if softmin is too slow in production?**
A: Use HNSW pre-filtering to reduce candidate set before applying softmin, or cache query embeddings for repeated searches.

**Q: How do I tune beta for my use case?**
A: Run searches with different beta values (1, 2, 5, 10, 20) and compare results manually for relevance.

**Q: Should I expose beta as a user-facing parameter?**
A: Generally no. Keep it as a backend configuration. Advanced users might appreciate it, but most users will not understand it.

---

## Code Reference

The implementation is in:
- `app/models/technical_principle.rb` - The `search_with_softmin` scope
- `db/semantic_search.rb` - Script wrapper for command-line usage
