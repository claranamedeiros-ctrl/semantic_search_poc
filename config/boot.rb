# frozen_string_literal: true

ENV['BUNDLE_GEMFILE'] ||= File.expand_path('../Gemfile', __dir__)

require 'bundler/setup'
require 'bootsnap/setup'

# Load environment variables from .env.poc for the poc environment
require 'dotenv'
Dotenv.load(File.expand_path('../.env.poc', __dir__))
