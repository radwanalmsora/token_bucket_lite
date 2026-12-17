# frozen_string_literal: true

module TokenBucketLite
  class TimeoutError < StandardError; end

  # A thread-safe, in-memory token bucket.
  #
  #   bucket = TokenBucketLite::Bucket.new(capacity: 10, refill_rate: 5)
  #   bucket.try_consume   # => true / false
  #   bucket.consume(2, timeout: 3)  # blocks until available or raises TimeoutError
  class Bucket
    attr_reader :capacity, :refill_rate

    # capacity    - max tokens the bucket holds (also the allowed burst size)
    # refill_rate - tokens added per second (Float or Integer, > 0)
    # clock       - callable returning monotonic seconds (injectable for tests)
    def initialize(capacity:, refill_rate:, clock: nil)
      raise ArgumentError, "capacity must be a positive number" unless capacity.is_a?(Numeric) && capacity.positive?
      raise ArgumentError, "refill_rate must be a positive number" unless refill_rate.is_a?(Numeric) && refill_rate.positive?

      @capacity = capacity
      @refill_rate = refill_rate.to_f
      @clock = clock || -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
      @tokens = capacity.to_f
      @last_refill = @clock.call
      @mutex = Mutex.new
    end

    # Takes +count+ tokens if available. Never blocks. Returns true/false.
    def try_consume(count = 1)
      validate_count!(count)
      @mutex.synchronize do
        refill
        return false if @tokens < count

        @tokens -= count
        true
      end
    end

    # Takes +count+ tokens, sleeping until they are available.
    # Raises TimeoutError if +timeout+ seconds pass first (nil = wait forever).
    def consume(count = 1, timeout: nil)
      validate_count!(count)
      raise ArgumentError, "count exceeds capacity, it can never be satisfied" if count > @capacity

      deadline = timeout && (@clock.call + timeout)
      loop do
        wait = @mutex.synchronize do
          refill
          if @tokens >= count
            @tokens -= count
            return true
          end
          (count - @tokens) / @refill_rate
        end

        if deadline && @clock.call + wait > deadline
          raise TimeoutError, "could not get #{count} token(s) within #{timeout}s"
        end

        sleep(wait)
      end
    end

    # Tokens currently available (after refill).
    def tokens
      @mutex.synchronize do
        refill
        @tokens
      end
    end

    # Seconds until +count+ tokens will be available (0.0 if already available).
    def retry_after(count = 1)
      validate_count!(count)
      @mutex.synchronize do
        refill
        missing = count - @tokens
        missing.positive? ? missing / @refill_rate : 0.0
      end
    end

    # True when the bucket is completely full (used for cleanup by Limiter).
    def full?
      tokens >= @capacity
    end

    private

    def refill
      now = @clock.call
      elapsed = now - @last_refill
      return unless elapsed.positive?

      @tokens = [@capacity.to_f, @tokens + elapsed * @refill_rate].min
      @last_refill = now
    end

    def validate_count!(count)
      raise ArgumentError, "count must be a positive number" unless count.is_a?(Numeric) && count.positive?
    end
  end
end
