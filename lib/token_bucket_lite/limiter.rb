# frozen_string_literal: true

module TokenBucketLite
  # One bucket per key (IP address, user id, API key...).
  #
  #   limiter = TokenBucketLite::Limiter.new(capacity: 100, refill_rate: 10)
  #   limiter.allow?("1.2.3.4")        # => true / false
  #   limiter.retry_after("1.2.3.4")   # => seconds to wait
  class Limiter
    def initialize(capacity:, refill_rate:, clock: nil, cleanup_every: 1000)
      @capacity = capacity
      @refill_rate = refill_rate
      @clock = clock
      @cleanup_every = cleanup_every
      @buckets = {}
      @calls = 0
      @mutex = Mutex.new
    end

    def allow?(key, count = 1)
      bucket_for(key).try_consume(count)
    end

    def retry_after(key, count = 1)
      bucket_for(key).retry_after(count)
    end

    def size
      @mutex.synchronize { @buckets.size }
    end

    # Drops buckets that are full again (they behave exactly like new ones).
    def cleanup
      @mutex.synchronize { @buckets.delete_if { |_, bucket| bucket.full? } }
      nil
    end

    private

    def bucket_for(key)
      @mutex.synchronize do
        @calls += 1
        if (@calls % @cleanup_every).zero?
          @buckets.delete_if { |k, bucket| k != key && bucket.full? }
        end
        @buckets[key] ||= Bucket.new(capacity: @capacity, refill_rate: @refill_rate, clock: @clock)
      end
    end
  end
end
