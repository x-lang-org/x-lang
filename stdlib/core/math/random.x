// X standard library: deterministic pseudo-random numbers (module random)
//
// The generator is xorshift32 with a fixed non-zero state; seeds are masked
// to 32 bits and a zero seed maps to 0x9E3779B9.  Random state is explicit:
// no hidden global seed is used.  Secure randomness belongs to crypto.

module random

import errors
import limits
import math

record Random {
    state: integer,
}

function random_from_seed(seed: integer) -> Random {
    let mutable value = seed & 4294967295
    if value == 0 then {
        value = 2654435769
    }
    return Random(state: value)
}

function random_next_u32(mutable state: Random) -> integer {
    let mutable x = state.state & 4294967295
    x = x ^ ((x << 13) & 4294967295)
    x = x ^ (x >> 17)
    x = x ^ ((x << 5) & 4294967295)
    x = x & 4294967295
    if x == 0 then {
        x = 2654435769
    }
    state.state = x
    return x
}

function random_next_integer(mutable state: Random) -> integer {
    return random_next_u32(state)
}

function random_next_below(mutable state: Random, bound: integer) -> integer {
    if bound <= 0 or bound > 4294967296 then {
        _runtime_fail("random.next_below: bound must be between 1 and 4294967296")
    }
    let limit = 4294967296 - (4294967296 % bound)
    let mutable x = random_next_u32(state)
    while x >= limit {
        x = random_next_u32(state)
    }
    return x % bound
}

function random_next_float(mutable state: Random) -> float {
    return (random_next_u32(state) as float) / 4294967296.0
}

function random_boolean(mutable state: Random) -> boolean {
    return (random_next_u32(state) & 1) == 1
}

function random_range(mutable state: Random, low: integer, high: integer) -> integer {
    if low >= high then {
        _runtime_fail("random.range: low must be less than high")
    }
    let span = math.checked_sub(high, low)
    when span is {
        Option.some(value: width) => {
            if width <= 0 or width > 4294967296 then {
                _runtime_fail("random.range: range width must be between 1 and 4294967296")
            }
            return low + random_next_below(state, width)
        }
        Option.none => {
            _runtime_fail("random.range: range is too wide")
        }
    }
}

function random_choose<T>(mutable state: Random, items: [T]) -> Option<T> {
    if items.length() == 0 then {
        return Option.none
    }
    let index = random_next_below(state, items.length())
    return Option.some(value: items[index])
}

function random_shuffle<T>(mutable state: Random, mutable items: [T]) {
    let mutable i = items.length() - 1
    while i > 0 {
        let j = random_next_below(state, i + 1)
        let saved = items[i]
        items[i] = items[j]
        items[j] = saved
        i -= 1
    }
}

function random_reseed(mutable state: Random, seed: integer) {
    let mutable value = seed & 4294967295
    if value == 0 then {
        value = 2654435769
    }
    state.state = value
}

// 64-bit draws returned as signed 64-bit bit patterns, matching bits/hash.
function random_next_u64(mutable state: Random) -> integer {
    let high = random_next_u32(state)
    let low = random_next_u32(state)
    return (high << 32) | low
}

// Non-negative 63-bit draw in 0..9223372036854775807.
function random_next_u63(mutable state: Random) -> integer {
    let high = random_next_u32(state) & 2147483647
    let low = random_next_u32(state)
    return high * 4294967296 + low
}

function random_next_float64(mutable state: Random) -> float {
    let bits = random_next_u63(state) >> 11
    return (bits as float) / 9007199254740992.0
}

function random_next_float32(mutable state: Random) -> float {
    let bits = random_next_u32(state) >> 8
    return (bits as float) / 16777216.0
}

// Rejection-sampled uniform integer in 0..bound-1 for any positive bound.
function random_next_below_wide(mutable state: Random, bound: integer) -> integer {
    if bound <= 0 then {
        _runtime_fail("random.next_below_wide: bound must be positive")
    }
    let maximum = limits.INTEGER_MAX
    let remainder = ((maximum % bound) + 1) % bound
    let accepted_maximum = maximum - remainder
    let mutable value = random_next_u63(state)
    while value > accepted_maximum {
        value = random_next_u63(state)
    }
    return value % bound
}

// Box-Muller transform producing two independent standard normal values.
function random_next_gaussian_pair(mutable state: Random) -> (float, float) {
    let u1 = 1.0 - random_next_float(state)
    let u2 = random_next_float(state)
    let radius = math.sqrt(-2.0 * math.log(u1))
    let angle = 2.0 * math.PI * u2
    return (radius * math.cos(angle), radius * math.sin(angle))
}

function random_next_gaussian(mutable state: Random) -> float {
    let (first, second) = random_next_gaussian_pair(state)
    return first
}

function random_next_normal(mutable state: Random, mean: float, standard_deviation: float) -> float {
    if standard_deviation < 0.0 or math.is_nan(standard_deviation) then {
        _runtime_fail("random.next_normal: standard deviation must not be negative")
    }
    return mean + standard_deviation * random_next_gaussian(state)
}

function random_next_exponential(mutable state: Random, rate: float) -> float {
    if not (rate > 0.0) then {
        _runtime_fail("random.next_exponential: rate must be positive")
    }
    let u = random_next_float(state)
    if u == 0.0 then {
        return 0.0
    }
    return -math.log(1.0 - u) / rate
}

// Number of failures before the first success, with probability in (0, 1].
function random_next_geometric(mutable state: Random, probability: float) -> integer {
    if probability <= 0.0 or probability > 1.0 or math.is_nan(probability) then {
        _runtime_fail("random.next_geometric: probability must be in (0, 1]")
    }
    if probability == 1.0 then {
        return 0
    }
    let u = random_next_float(state)
    if u == 0.0 then {
        return 0
    }
    let ratio = math.log(1.0 - u) / math.log(1.0 - probability)
    if ratio >= 9223372036854775807.0 or math.is_nan(ratio) then {
        _runtime_fail("random.next_geometric: sample exceeds integer range")
    }
    return math.floor(ratio) as integer
}

function random_next_bernoulli(mutable state: Random, probability: float) -> boolean {
    if probability < 0.0 or probability > 1.0 or math.is_nan(probability) then {
        _runtime_fail("random.next_bernoulli: probability must be in [0, 1]")
    }
    return random_next_float(state) < probability
}

function random_perm(mutable state: Random, count: integer) -> [integer] {
    if count < 0 then {
        _runtime_fail("random.perm: count must not be negative")
    }
    let mutable items: [integer] = []
    let mutable i = 0
    while i < count {
        items.push(i)
        i += 1
    }
    random_shuffle(state, items)
    return items
}

function random_sample<T>(mutable state: Random, items: [T], count: integer) -> [T] {
    let total = items.length()
    if count < 0 or count > total then {
        _runtime_fail("random.sample: count must be between 0 and the number of items")
    }
    let mutable pool: [T] = []
    let mutable i = 0
    while i < total {
        pool.push(items[i])
        i += 1
    }
    i = 0
    while i < count {
        let j = i + random_next_below(state, total - i)
        let saved = pool[i]
        pool[i] = pool[j]
        pool[j] = saved
        i += 1
    }
    let mutable out: [T] = []
    i = 0
    while i < count {
        out.push(pool[i])
        i += 1
    }
    return out
}

function random_weighted_choose<T>(mutable state: Random, items: [T], weights: [integer]) -> Option<T> {
    if items.length() != weights.length() then {
        _runtime_fail("random.weighted_choose: items and weights must have the same length")
    }
    if items.length() == 0 then {
        return Option.none
    }
    let mutable total = 0
    let mutable i = 0
    while i < weights.length() {
        let weight = weights[i]
        if weight < 0 then {
            _runtime_fail("random.weighted_choose: weights must not be negative")
        }
        let sum = math_checked_add(total, weight)
        when sum is {
            Option.some(value: value) => { total = value }
            Option.none => {
                _runtime_fail("random.weighted_choose: total weight overflows integer")
                return Option.none
            }
        }
        i += 1
    }
    if total == 0 then {
        return Option.none
    }
    let target = random_next_below_wide(state, total)
    let mutable cumulative = 0
    i = 0
    while i < weights.length() {
        cumulative += weights[i]
        if target < cumulative then {
            return Option.some(value: items[i])
        }
        i += 1
    }
    return Option.none
}
