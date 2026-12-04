# Counters for `rate_limit` in controllers.
#
# An in-memory store works because Puma runs a single process (no `workers` in
# config/puma.rb), so every request sees the same counters. Counters reset on
# deploy, which is fine for throttling. If Puma ever runs several workers,
# switch this to a shared store (for example Solid Cache or Redis).
RATE_LIMIT_STORE = ActiveSupport::Cache::MemoryStore.new
