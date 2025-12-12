# frozen_string_literal: true

source 'https://rubygems.org'

ruby '3.4.5'

# Rails
gem 'rails', '~> 8.0'
gem 'puma', '~> 6.0'

# Database
gem 'pg', '~> 1.5'
gem 'neighbor', '~> 0.4'  # pgvector integration for vector similarity search

# AI / LLM Integration
gem 'ruby_llm', '~> 1.6.2'
gem 'ruby_llm-schema', '~> 0.2.1'

# Utilities
gem 'dotenv-rails', '~> 3.1'
gem 'bootsnap', require: false
gem 'bcrypt', '~> 3.1'  # For has_secure_password
gem 'benchmark'  # Required for Ruby 3.5+ compatibility

# CSV is no longer a default gem in Ruby 3.4+
gem 'csv'

# Development and testing
group :development, :test do
  gem 'debug', platforms: %i[mri windows], require: 'debug/prelude'
  gem 'pry-rails'
end

group :development do
  gem 'listen', '~> 3.5'
end
