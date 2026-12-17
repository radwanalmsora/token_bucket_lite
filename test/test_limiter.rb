# frozen_string_literal: true

require_relative "test_helper"

class TestLimiter < Minitest::Test
  def setup
    @clock = FakeClock.new
    @limiter = TokenBucketLite::Limiter.new(capacity: 2, refill_rate: 1, clock: @clock)
  end

  def test_keys_are_independent
    2.times { assert @limiter.allow?("a") }
    refute @limiter.allow?("a")
    assert @limiter.allow?("b")
  end

  def test_retry_after
    2.times { @limiter.allow?("a") }
    assert_in_delta 1.0, @limiter.retry_after("a")
  end

  def test_cleanup_removes_full_buckets
    @limiter.allow?("a")
    @limiter.allow?("b")
    assert_equal 2, @limiter.size
    @clock.advance(10)
    @limiter.cleanup
    assert_equal 0, @limiter.size
  end
end
