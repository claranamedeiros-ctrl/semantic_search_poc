# frozen_string_literal: true

RubyLLM.configure do |config|
  config.request_timeout = ENV.fetch('RUBY_LLM_REQUEST_TIMEOUT', 600)
  config.max_retries = ENV.fetch('RUBY_LLM_MAX_RETRIES', 6)
  config.retry_interval = 0.5
  config.retry_backoff_factor = 2
  config.openai_api_key = ENV.fetch('OPENAI_API_KEY', nil)
end
