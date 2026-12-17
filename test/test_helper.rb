# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "token_bucket_lite"
require "minitest/autorun"

# Manually advanced clock so tests never sleep.
class FakeClock
  attr_accessor :now

  def initialize(now = 0.0)
    @now = now
  end

  def call
    @now
  end

  def advance(seconds)
    @now += seconds
  end
end
