// X standard library: extended I/O capability helpers (module ioext)
//
// Fills in the standard-I/O building blocks that are not covered by the
// platform io/network/time modules: bounded transfer limits, manual-reset
// events, counting semaphores, timestamp conversion helpers, and atomic
// cache-line sizing.  Event and semaphore wait loops are built from the
// native atomic primitives in sync; blocking waits cooperate with the
// scheduler with thread.yield.

module ioext

import bytes
import limits
import os
import path
import sync
import thread
import time
import errors

// Typical x86-64/ARM64 cache line size used for atomic padding.
constant IOEXT_CACHE_LINE = 64
constant IOEXT_MAX_NAME_BYTES = 255
constant IOEXT_MAX_PATH_BYTES = 4096
constant IOEXT_HOST_NAME_MAX = 255

record IoEvent {
    flag: SyncAtomicBoolean,
}

record IoSemaphore {
    permits: SyncAtomicInteger,
}

record IoCondition {
    generation: SyncAtomicInteger,
}

function ioext_unwrap_boolean(result: Result<boolean, Error>) -> boolean {
    let mutable out = false
    when result is {
        Result.ok(value: value) => { out = value }
        Result.error(problem: e) => { _runtime_fail("ioext: atomic operation failed: " + e.message) }
    }
    return out
}

function ioext_unwrap_integer(result: Result<integer, Error>) -> integer {
    let mutable out = 0
    when result is {
        Result.ok(value: value) => { out = value }
        Result.error(problem: e) => { _runtime_fail("ioext: atomic operation failed: " + e.message) }
    }
    return out
}

// ---------------------------------------------------------------------------
// Transfer limits.  A non-negative integer is a bounded byte/element count;
// -1 represents the unlimited sentinel (std.Io.Limit.unlimited).

function ioext_limit_limited(count: integer) -> integer {
    if count < 0 then {
        return 0
    }
    return count
}

function ioext_limit_limited64(count: integer) -> integer {
    if count < 0 then {
        return 0
    }
    return count
}

function ioext_limit_count_vec(data: [Bytes]) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < data.length() {
        total += bytes.length(data[i])
        i += 1
    }
    return total
}

function ioext_limit_min(a: integer, b: integer) -> integer {
    if a < 0 then {
        return b
    }
    if b < 0 then {
        return a
    }
    if a < b then {
        return a
    }
    return b
}

function ioext_limit_max(a: integer, b: integer) -> integer {
    if a < 0 or b < 0 then {
        return -1
    }
    if a > b then {
        return a
    }
    return b
}

function ioext_limit_min_int(limit: integer, count: integer) -> integer {
    if limit < 0 then {
        return count
    }
    if count < limit then {
        return count
    }
    return limit
}

function ioext_limit_min_int64(limit: integer, count: integer) -> integer {
    return ioext_limit_min_int(limit, count)
}

function ioext_limit_slice<T>(limit: integer, items: [T]) -> [T] {
    let take = ioext_limit_min_int(limit, items.length())
    let mutable out: [T] = []
    let mutable i = 0
    while i < take {
        out.push(items[i])
        i += 1
    }
    return out
}

function ioext_limit_slice_const<T>(limit: integer, items: [T]) -> [T] {
    return ioext_limit_slice(limit, items)
}

function ioext_limit_slice1<T>(limit: integer, items: [T]) -> [T] {
    let total = items.length()
    let mutable take = total
    if limit >= 0 and limit < total then {
        take = limit + 1
        if take > total then {
            take = total
        }
    }
    let mutable out: [T] = []
    let mutable i = 0
    while i < take {
        out.push(items[i])
        i += 1
    }
    return out
}

function ioext_limit_to_int(limit: integer) -> Option<integer> {
    if limit < 0 then {
        return Option.none
    }
    return Option.some(value: limit)
}

function ioext_limit_to_int64(limit: integer) -> Option<integer> {
    return ioext_limit_to_int(limit)
}

function ioext_limit_nonzero(limit: integer) -> boolean {
    if limit < 0 then {
        return true
    }
    return limit > 0
}

function ioext_limit_subtract(limit: integer, amount: integer) -> Option<integer> {
    if limit < 0 then {
        return Option.some(value: -1)
    }
    if amount < 0 or amount > limit then {
        return Option.none
    }
    return Option.some(value: limit - amount)
}

// ---------------------------------------------------------------------------
// Manual-reset event.

function ioext_event() -> IoEvent {
    return IoEvent(flag: sync.atomic_boolean(false))
}

function ioext_event_set(event: IoEvent) {
    let result = sync.atomic_boolean_store(event.flag, true)
    when result is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { _runtime_fail("ioext: event set failed: " + e.message) }
    }
}

function ioext_event_reset(event: IoEvent) {
    let result = sync.atomic_boolean_store(event.flag, false)
    when result is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { _runtime_fail("ioext: event reset failed: " + e.message) }
    }
}

function ioext_event_is_set(event: IoEvent) -> boolean {
    return ioext_unwrap_boolean(sync.atomic_boolean_load(event.flag))
}

function ioext_event_wait(event: IoEvent) {
    while not ioext_event_is_set(event) {
        thread.yield()
    }
}

function ioext_event_wait_timeout(event: IoEvent, timeout_nanoseconds: integer) -> boolean {
    if ioext_event_is_set(event) then {
        return true
    }
    if timeout_nanoseconds <= 0 then {
        return false
    }
    let deadline = time.monotonic()
    while not ioext_event_is_set(event) {
        if time.duration_nanoseconds(time.since(deadline)) >= timeout_nanoseconds then {
            return false
        }
        thread.yield()
    }
    return true
}

// ---------------------------------------------------------------------------
// Counting semaphore.

function ioext_semaphore(initial: integer) -> IoSemaphore {
    let mutable count = initial
    if count < 0 then {
        count = 0
    }
    return IoSemaphore(permits: sync.atomic_integer(count))
}

function ioext_semaphore_post(semaphore: IoSemaphore) {
    let result = sync.atomic_integer_add(semaphore.permits, 1)
    when result is {
        Result.ok(value: ignored) => { }
        Result.error(problem: e) => { _runtime_fail("ioext: semaphore post failed: " + e.message) }
    }
}

function ioext_semaphore_try_wait(semaphore: IoSemaphore) -> boolean {
    let mutable done = false
    let mutable acquired = false
    while not done {
        let loaded = sync.atomic_integer_load(semaphore.permits)
        let count = ioext_unwrap_integer(loaded)
        if count <= 0 then {
            done = true
        } else {
            let swapped = sync.atomic_integer_compare_exchange(semaphore.permits, count, count - 1)
            when swapped is {
                Result.ok(value: outcome) => {
                    if outcome.swapped then {
                        acquired = true
                        done = true
                    }
                }
                Result.error(problem: e) => {
                    _runtime_fail("ioext: semaphore wait failed: " + e.message)
                }
            }
        }
    }
    return acquired
}

function ioext_semaphore_wait(semaphore: IoSemaphore) {
    while not ioext_semaphore_try_wait(semaphore) {
        thread.yield()
    }
}

function ioext_semaphore_wait_timeout(semaphore: IoSemaphore, timeout_nanoseconds: integer) -> boolean {
    if ioext_semaphore_try_wait(semaphore) then {
        return true
    }
    if timeout_nanoseconds <= 0 then {
        return false
    }
    let deadline = time.monotonic()
    while not ioext_semaphore_try_wait(semaphore) {
        if time.duration_nanoseconds(time.since(deadline)) >= timeout_nanoseconds then {
            return false
        }
        thread.yield()
    }
    return true
}

// ---------------------------------------------------------------------------
// Generation-counted condition variable.  Waiters observe the generation
// before releasing their lock and wait for it to change; broadcast and
// signal advance the generation.

function ioext_condition() -> IoCondition {
    return IoCondition(generation: sync.atomic_integer(0))
}

function ioext_condition_generation(condition: IoCondition) -> integer {
    return ioext_unwrap_integer(sync.atomic_integer_load(condition.generation))
}

function ioext_condition_broadcast(condition: IoCondition) -> integer {
    return ioext_unwrap_integer(sync.atomic_integer_add(condition.generation, 1))
}

function ioext_condition_signal(condition: IoCondition) -> integer {
    return ioext_unwrap_integer(sync.atomic_integer_add(condition.generation, 1))
}

function ioext_condition_wait(condition: IoCondition, generation: integer) -> integer {
    while ioext_condition_generation(condition) == generation {
        thread.yield()
    }
    return ioext_condition_generation(condition)
}

function ioext_condition_wait_timeout(condition: IoCondition, generation: integer, timeout_nanoseconds: integer) -> integer {
    let current = ioext_condition_generation(condition)
    if current != generation then {
        return current
    }
    if timeout_nanoseconds <= 0 then {
        return generation
    }
    let deadline = time.monotonic()
    while ioext_condition_generation(condition) == generation {
        if time.duration_nanoseconds(time.since(deadline)) >= timeout_nanoseconds then {
            return generation
        }
        thread.yield()
    }
    return ioext_condition_generation(condition)
}

// ---------------------------------------------------------------------------
// Timestamp conversion helpers (Instant is a nanosecond count in time).

function ioext_timestamp_zero() -> Instant {
    return Instant(nanoseconds: 0)
}

function ioext_timestamp_from_nanoseconds(nanoseconds: integer) -> Instant {
    return Instant(nanoseconds: nanoseconds)
}

function ioext_timestamp_to_nanoseconds(timestamp: Instant) -> integer {
    return timestamp.nanoseconds
}

function ioext_timestamp_to_microseconds(timestamp: Instant) -> integer {
    return timestamp.nanoseconds / 1000
}

function ioext_timestamp_to_milliseconds(timestamp: Instant) -> integer {
    return timestamp.nanoseconds / 1000000
}

function ioext_timestamp_to_seconds(timestamp: Instant) -> integer {
    return timestamp.nanoseconds / 1000000000
}

function ioext_duration_from_microseconds(count: integer) -> Duration {
    return Duration(nanoseconds: count * 1000)
}

function ioext_duration_zero() -> Duration {
    return Duration(nanoseconds: 0)
}

function ioext_duration_max() -> Duration {
    return Duration(nanoseconds: limits.INTEGER_MAX)
}

// ---------------------------------------------------------------------------
// Process path helpers.

function ioext_executable_dir_path() -> Result<string, Error> {
    let located = os.executable_path()
    when located is {
        Result.ok(value: executable) => {
            return Result.ok(value: path.directory_name(executable))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "ioext: executable path unavailable"))
}

// ---------------------------------------------------------------------------
// Cache-line helpers.

function ioext_cache_line_for_cpu() -> integer {
    return IOEXT_CACHE_LINE
}
