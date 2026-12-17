# frozen_string_literal: true

require_relative "lib/token_bucket_lite/version"

Gem::Specification.new do |spec|
  spec.name          = "token_bucket_lite"
  spec.version       = TokenBucketLite::VERSION
  spec.authors       = ["Radwan Almsora"]
  spec.email         = ["retwan.tech@gmail.com"]

  spec.summary       = "Tiny thread-safe in-memory token bucket rate limiter. No Redis, no dependencies."
  spec.description   = "A lightweight token bucket rate limiter for Ruby. Supports non-blocking and blocking " \
                       "consumption, per-key limiting (IP, user, API key) and automatic cleanup. Pure Ruby, zero dependencies."
  spec.homepage      = "https://github.com/radwanalmsora/token_bucket_lite"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 2.7.0"

  spec.metadata["homepage_uri"]    = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"]   = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir["lib/**/*.rb", "README.md", "LICENSE.txt", "CHANGELOG.md"]
  spec.require_paths = ["lib"]
end
