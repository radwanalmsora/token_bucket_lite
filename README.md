# token_bucket_lite

Tiny, thread-safe, in-memory token bucket rate limiter for Ruby. No Redis, no dependencies.

## Install

```ruby
gem "token_bucket_lite"
```

## Usage

```ruby
require "token_bucket_lite"

# Single bucket: burst of 10, refills 5 tokens per second
bucket = TokenBucketLite::Bucket.new(capacity: 10, refill_rate: 5)

bucket.try_consume          # => true / false (never blocks)
bucket.consume(2, timeout: 3) # blocks until ready, raises TokenBucketLite::TimeoutError
bucket.retry_after(3)       # => seconds until 3 tokens are available
bucket.tokens               # => tokens available right now

# One bucket per key (IP, user id, API key)
limiter = TokenBucketLite::Limiter.new(capacity: 100, refill_rate: 10)
limiter.allow?("1.2.3.4")       # => true / false
limiter.retry_after("1.2.3.4")  # => Retry-After seconds
```

Rack-style example:

```ruby
unless limiter.allow?(request.ip)
  return [429, { "Retry-After" => limiter.retry_after(request.ip).ceil.to_s }, ["Too Many Requests"]]
end
```

## Notes

- Uses a monotonic clock, so system time changes don't affect it.
- State lives in process memory: with several processes/servers each has its own limits.

## License

MIT
