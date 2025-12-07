# frozen_string_literal: true

require_relative 'boot'

require 'rails/all'

# Require the gems listed in Gemfile
Bundler.require(*Rails.groups)

module SemanticSearchPoc
  class Application < Rails::Application
    config.load_defaults 8.0

    # Configuration for the application, engines, and railties goes here.
    config.autoload_lib(ignore: %w[assets tasks])

    # Autoload app directories
    config.autoload_paths += %W[
      #{config.root}/app/agents
      #{config.root}/app/services
    ]

    # Time zone
    config.time_zone = 'UTC'
  end
end
