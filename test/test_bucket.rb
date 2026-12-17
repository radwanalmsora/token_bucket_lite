# frozen_string_literal: true

require_relative "test_helper"

class TestBucket < Minitest::Test
  def setup
    @clock = FakeClock.new
    @bucket = TokenBucketLite::Bucket.new(capacity: 5, refill_rate: 1, clock: @clock)
  end

  def test_starts_full_and_allows_burst
    5.times { assert @bucket.try_consume }
    refute @bucket.try_consume
  end

  def test_refills_over_time
    5.times { @bucket.try_consume }
    @clock.advance(2)
    assert @bucket.try_consume(2)
    refute @bucket.try_consume
  end

  def test_never_exceeds_capacity
    @clock.advance(1000)
    assert_in_delta 5.0, @bucket.tokens
  end

  def test_retry_after
    5.times { @bucket.try_consume }
    assert_in_delta 3.0, @bucket.retry_after(3)
    assert_in_delta 0.0, TokenBucketLite::Bucket.new(capacity: 5, refill_rate: 1, clock: @clock).retry_after
  end

  def test_fractional_refill
    5.times { @bucket.try_consume }
    @clock.advance(0.5)
    refute @bucket.try_consume
    @clock.advance(0.5)
    assert @bucket.try_consume
  end

  def test_consume_times_out
    5.times { @bucket.try_consume }
    assert_raises(TokenBucketLite::TimeoutError) { @bucket.consume(3, timeout: 1) }
  end

  def test_consume_blocks_then_succeeds
    bucket = TokenBucketLite::Bucket.new(capacity: 2, refill_rate: 20)
    2.times { bucket.try_consume }
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert bucket.consume(1, timeout: 2)
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 1
  end

  def test_rejects_bad_arguments
    assert_raises(ArgumentError) { TokenBucketLite::Bucket.new(capacity: 0, refill_rate: 1) }
    assert_raises(ArgumentError) { TokenBucketLite::Bucket.new(capacity: 1, refill_rate: -1) }
    assert_raises(ArgumentError) { @bucket.try_consume(0) }
    assert_raises(ArgumentError) { @bucket.consume(10) }
  end

  def test_thread_safety
    bucket = TokenBucketLite::Bucket.new(capacity: 100, refill_rate: 0.001)
    granted = Queue.new
    Array.new(10) { Thread.new { 20.times { granted << 1 if bucket.try_consume } } }.each(&:join)
    assert_equal 100, granted.size
  end
end
