<p align="center">
  <img src="docs/hero.svg" alt="token_bucket_lite: tiny, in-memory rate limiting for Ruby" width="100%">
</p>

<p align="center">
  <a href="https://rubygems.org/gems/token_bucket_lite"><img src="https://img.shields.io/gem/v/token_bucket_lite.svg?color=6366f1" alt="Gem version"></a>
  <a href="https://rubygems.org/gems/token_bucket_lite"><img src="https://img.shields.io/gem/dt/token_bucket_lite.svg?color=6366f1" alt="Downloads"></a>
  <a href="https://github.com/radwanalmsora/token_bucket_lite/actions/workflows/ci.yml"><img src="https://github.com/radwanalmsora/token_bucket_lite/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/ruby-%3E%3D%202.7-CC342D.svg" alt="Ruby 2.7+">
  <a href="LICENSE.txt"><img src="https://img.shields.io/badge/license-MIT-green.svg" alt="MIT license"></a>
</p>

**token_bucket_lite** is a small, dependency-free rate limiter for Ruby. It uses the classic
[token bucket](https://en.wikipedia.org/wiki/Token_bucket) algorithm, lives entirely in process
memory, and is safe to share between threads. No Redis, no background threads, no setup.

## Why this gem

| | |
|---|---|
| **Zero dependencies** | Pure Ruby standard library. |
| **Thread-safe** | Every bucket is protected by a mutex. |
| **Burst friendly** | Allow short spikes while enforcing a steady average rate. |
| **Blocking or not** | `try_consume` answers instantly, `consume` waits its turn. |
| **Per-key limits** | One bucket per IP, user or API key, with automatic cleanup. |
| **Testable** | Inject a fake clock and test time-based logic without `sleep`. |
| **Robust timing** | Uses a monotonic clock, so system clock changes never break limits. |

## Install

```ruby
# Gemfile
gem "token_bucket_lite"
```

or

```bash
gem install token_bucket_lite
```

## Quick start

```ruby
require "token_bucket_lite"

# Burst of up to 10, then a steady 5 per second
bucket = TokenBucketLite::Bucket.new(capacity: 10, refill_rate: 5)

bucket.try_consume   # => true   (token taken)
bucket.try_consume   # => true
bucket.tokens        # => 8.0 (approximately, refill is continuous)
bucket.retry_after   # => 0.0    (a token is available right now)
```

Limit each client separately:

```ruby
limiter = TokenBucketLite::Limiter.new(capacity: 100, refill_rate: 10)

limiter.allow?("203.0.113.7")        # => true or false
limiter.retry_after("203.0.113.7")   # => seconds until the next request would pass
```

## How it works

<p align="center">
  <img src="docs/how-it-works.svg" alt="Diagram: a request is allowed when the bucket has enough tokens, otherwise rejected" width="100%">
</p>

A bucket holds tokens. Each request spends some, and tokens drip back in at a fixed speed.
Only two numbers control the behaviour:

| Option | Meaning | Think of it as |
|---|---|---|
| `capacity` | The most tokens the bucket can hold. | The **burst size** |
| `refill_rate` | Tokens added per second. | The **sustained rate** |

## Bursts and refill

<p align="center">
  <img src="docs/burst-and-refill.svg" alt="Chart: a burst empties the bucket, then it refills at a constant rate up to capacity" width="100%">
</p>

A full bucket lets a client send a burst right away. After that, requests are only accepted as fast
as tokens come back. Idle time is never wasted up to `capacity`, and never accumulates beyond it.

### Picking the numbers

| You want | `capacity` | `refill_rate` |
|---|---|---|
| 60 requests per minute, bursts up to 10 | `10` | `1` |
| 5 requests per second to an external API | `5` | `5` |
| 1000 requests per hour, bursts up to 50 | `50` | `1000 / 3600.0` |
| One request every 2 seconds, no bursts | `1` | `0.5` |

## One bucket per key

<p align="center">
  <img src="docs/per-key.svg" alt="Diagram: a limiter keeps an independent bucket for each key" width="100%">
</p>

`Limiter` creates a bucket the first time it sees a key. Buckets that are full again are
indistinguishable from new ones, so they are removed automatically and memory stays flat.

## Recipes

### Rack middleware

```ruby
require "token_bucket_lite"

class RateLimit
  def initialize(app, capacity: 60, refill_rate: 1)
    @app = app
    @limiter = TokenBucketLite::Limiter.new(capacity: capacity, refill_rate: refill_rate)
  end

  def call(env)
    ip = env["REMOTE_ADDR"]
    return @app.call(env) if @limiter.allow?(ip)

    wait = @limiter.retry_after(ip).ceil
    [429, { "content-type" => "text/plain", "retry-after" => wait.to_s }, ["Too Many Requests\n"]]
  end
end

# config.ru
use RateLimit, capacity: 100, refill_rate: 10
```

### Rails controller

```ruby
class ApplicationController < ActionController::Base
  LIMITER = TokenBucketLite::Limiter.new(capacity: 30, refill_rate: 0.5)

  before_action do
    next if LIMITER.allow?(request.remote_ip)

    response.set_header("Retry-After", LIMITER.retry_after(request.remote_ip).ceil.to_s)
    head :too_many_requests
  end
end
```

### Throttle calls you make to someone else's API

`consume` blocks until a token is free, so a loop automatically runs at the allowed speed.

```ruby
api = TokenBucketLite::Bucket.new(capacity: 5, refill_rate: 5)   # about 5 calls per second

urls.each do |url|
  api.consume(timeout: 10)   # waits its turn, raises TokenBucketLite::TimeoutError after 10s
  fetch(url)
end
```

### Expensive operations cost more

Every method takes a token count, so heavy requests can weigh more than light ones.

```ruby
limiter = TokenBucketLite::Limiter.new(capacity: 10, refill_rate: 1)

limiter.allow?(user.id, 1)   # cheap read
limiter.allow?(user.id, 8)   # expensive export
```

### Testing without `sleep`

Pass any object that responds to `call` and returns seconds.

```ruby
class FakeClock
  attr_accessor :now
  def initialize; @now = 0.0; end
  def call; @now; end
end

clock  = FakeClock.new
bucket = TokenBucketLite::Bucket.new(capacity: 2, refill_rate: 1, clock: clock)

2.times { bucket.try_consume }
bucket.try_consume   # => false

clock.now += 1.0
bucket.try_consume   # => true
```

## API

### `TokenBucketLite::Bucket`

| Method | Returns | Description |
|---|---|---|
| `Bucket.new(capacity:, refill_rate:, clock: nil)` | bucket | Starts full. Both numbers must be positive. |
| `try_consume(count = 1)` | `true` / `false` | Takes tokens if available. Never blocks. |
| `consume(count = 1, timeout: nil)` | `true` | Waits for tokens. Raises `TimeoutError` when `timeout` seconds pass. Raises `ArgumentError` if `count` exceeds `capacity`. |
| `tokens` | `Float` | Tokens available right now. |
| `retry_after(count = 1)` | `Float` | Seconds until `count` tokens are available (`0.0` if already). |
| `full?` | `true` / `false` | Whether the bucket is at capacity. |
| `capacity`, `refill_rate` | numbers | The configured values. |

### `TokenBucketLite::Limiter`

| Method | Returns | Description |
|---|---|---|
| `Limiter.new(capacity:, refill_rate:, clock: nil, cleanup_every: 1000)` | limiter | Cleans idle buckets every `cleanup_every` calls. |
| `allow?(key, count = 1)` | `true` / `false` | Non-blocking check for one key. |
| `retry_after(key, count = 1)` | `Float` | Seconds that key must wait. |
| `size` | `Integer` | Number of buckets currently tracked. |
| `cleanup` | `nil` | Removes full buckets immediately. |

### Errors

| Error | When |
|---|---|
| `TokenBucketLite::TimeoutError` | `consume` could not get tokens before its `timeout`. |
| `ArgumentError` | Non-positive `capacity`, `refill_rate` or `count`, or `consume` asked for more than `capacity`. |

## Good to know

- **State lives in one process.** With several servers or several Puma workers, each has its own
  limits. For a global limit shared across machines, use a Redis based limiter instead.
- **Thread-safe, not fork-safe by sharing.** Buckets created before a fork are copied, not shared.
- **Fractional tokens are normal.** `tokens` is a `Float`, because refill is continuous.
- **No background threads.** Refill is computed lazily when a bucket is touched, so idle buckets cost nothing.

## Development

```bash
git clone https://github.com/radwanalmsora/token_bucket_lite.git
cd token_bucket_lite
bundle install
bundle exec rake test
```

## Contributing

Bug reports and pull requests are welcome on
[GitHub](https://github.com/radwanalmsora/token_bucket_lite). Please include a test with your change.

## License

Released under the [MIT License](LICENSE.txt).
